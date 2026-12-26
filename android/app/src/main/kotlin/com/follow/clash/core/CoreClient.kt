package com.follow.clash.core

import com.google.gson.Gson
import com.google.gson.JsonArray
import com.google.gson.JsonElement
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutionException
import java.util.concurrent.ScheduledThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference

/**
 * An error answer of the Core; [kind] is the stable `error.data.kind`, [state] a conflict's `error.data.state`,
 * [message] is for people only.
 */
class CoreCallException(
    val kind: String?,
    message: String,
    cause: Throwable? = null,
    state: String? = null,
) : Exception(message, cause) {
    /** Whether a replay found no saved apply it could run. */
    val nothingSaved = kind == "conflict" && (state == "accepted_absent" || state == "accepted_damaged")

    companion object {
        const val NOT_RUNNING = "not_running"
    }
}

private const val INITIAL_CREDIT = 4
private const val PROTOCOL_VERSION = 1

private val timeouts =
    ScheduledThreadPoolExecutor(1) { task -> Thread(task, "core-client-timeout").apply { isDaemon = true } }
        .apply { removeOnCancelPolicy = true }

private class Pending(
    val result: CompletableFuture<JsonElement?>,
    val onResult: ((Session, Long, JsonObject) -> Unit)? = null,
)

private class Call(
    val id: Long,
    val session: Session?,
    val result: CompletableFuture<JsonElement?>,
)

private class Watch(
    val callId: Long,
    val onBatch: (JsonElement) -> Unit,
)

/** One session with the Core and what waits on it; its end settles nothing of another session. */
private class Session {
    @Volatile
    var handle = 0L

    @Volatile
    var maxMessage = 0L
    val ended = AtomicBoolean()
    val pending = ConcurrentHashMap<Long, Pending>()
    val watches = ConcurrentHashMap<Long, Watch>()
    val endings = ConcurrentHashMap<Long, () -> Unit>()
}

/**
 * A JSON-RPC session of the service's own with the Core, opened on first use and kept for
 * the process: the VPN service reaches the Core through it with no Flutter engine alive.
 * Callbacks run on the Core's threads and must not block.
 */
class CoreClient(
    private val transport: FrameTransport,
    private val clientName: String = "flclash-service",
    private val clientVersion: String = "",
    private val timeoutMillis: Long = 30_000,
    private val asyncTimeoutMillis: Long = 180_000,
    private val log: (String) -> Unit = {},
) {
    private val gson = Gson()
    private val lock = Any()
    private val ids = AtomicLong()
    private val session = AtomicReference<Session?>()

    /** A call whose answer arrives when the Core has done it; it fails with [CoreCallException]. */
    fun callAsync(
        method: String,
        params: Any? = null,
    ): CompletableFuture<JsonElement?> = beginAsync(method, params).result

    private fun beginAsync(method: String, params: Any?): Call {
        val call = begin(method, params)
        expire(call, method, asyncTimeoutMillis)
        return call
    }

    fun call(
        method: String,
        params: Any? = null,
        timeoutMillis: Long = this.timeoutMillis,
    ): JsonElement? = await(begin(method, params), method, timeoutMillis)

    /** Passes a Core that is not running, and no other failure. */
    fun callIfRunning(method: String) {
        try {
            call(method)
        } catch (error: CoreCallException) {
            if (error.kind != CoreCallException.NOT_RUNNING) throw error
        }
    }

    /** Opens a stream method for its snapshot alone and unsubscribes at once. */
    fun snapshot(
        method: String,
        params: Map<String, Any?>,
        timeoutMillis: Long = this.timeoutMillis,
    ): JsonObject? {
        val call = begin(method, params + ("credit" to 0))
        try {
            return await(call, method, timeoutMillis) as? JsonObject
        } finally {
            cancel(call)
        }
    }

    private fun await(
        call: Call,
        method: String,
        timeoutMillis: Long,
    ): JsonElement? {
        try {
            return call.result.get(timeoutMillis, TimeUnit.MILLISECONDS)
        } catch (error: ExecutionException) {
            throw error.cause as? CoreCallException ?: CoreCallException(null, error.message.orEmpty(), error)
        } catch (error: TimeoutException) {
            if (call.result.cancel(true)) cancel(call)
            throw CoreCallException("timeout", "$method did not answer in $timeoutMillis ms", error)
        }
    }

    private fun expire(
        call: Call,
        method: String,
        millis: Long,
    ) {
        val timeout =
            timeouts.schedule(
                {
                    val error = CoreCallException("timeout", "$method did not answer in $millis ms")
                    if (call.result.completeExceptionally(error)) cancel(call)
                },
                millis,
                TimeUnit.MILLISECONDS,
            )
        call.result.whenComplete { _, _ -> timeout.cancel(false) }
    }

    private fun cancel(call: Call) {
        call.session?.let { notify(it, "\$/cancel", mapOf("id" to call.id)) }
    }

    /** Only a frame the session never took is safe to retry. A lost answer can follow a completed call. */
    fun send(method: String, params: Any? = null): Boolean {
        val call = beginAsync(method, params)
        call.result.whenComplete { _, error -> reportFailure(method, error) }
        return call.session != null
    }

    /**
     * Subscribes to a stream method. [onSnapshot] gets the snapshot the subscription opens with,
     * before any event; [onEvent] gets each element of each batch, and credit goes back as batches
     * are handled. Closing the result unsubscribes. [onLost] runs once if the stream cannot open
     * or the session ends under it, and not after a close.
     */
    fun watch(
        method: String,
        params: Map<String, Any?>,
        onLost: () -> Unit = {},
        onSnapshot: (JsonElement) -> Unit = {},
        onEvent: (JsonElement) -> Unit,
    ): AutoCloseable {
        val sub = AtomicLong(-1)
        val closed = AtomicBoolean()
        val lose = { if (!closed.getAndSet(true)) onLost() }
        val call =
            begin(method, params + ("credit" to INITIAL_CREDIT), onLost = lose) { live, callId, opened ->
                val id = opened.get("sub").asLong
                if (closed.get()) return@begin
                opened.get("snapshot")?.takeUnless { it.isJsonNull }?.let(onSnapshot)
                live.watches[id] =
                    Watch(callId) { batch ->
                        val elements = if (batch is JsonArray) batch.toList() else listOf(batch)
                        elements.forEach(onEvent)
                        notify(live, "\$/credit", mapOf("sub" to id, "n" to 1))
                    }
                sub.set(id)
                if (closed.get()) live.watches.remove(id)
            }
        call.result.whenComplete { _, error ->
            reportFailure(method, error)
            if (error != null) {
                // Closed first: an answer registering the watch now either sees it or has set sub before it is read.
                lose()
                call.session?.let {
                    it.endings.remove(call.id)
                    it.watches.remove(sub.get())
                }
            }
        }
        expire(call, method, asyncTimeoutMillis)
        return AutoCloseable {
            if (closed.getAndSet(true)) return@AutoCloseable
            call.result.complete(null)
            val live = call.session ?: return@AutoCloseable
            live.endings.remove(call.id)
            live.watches.remove(sub.get())
            cancel(call)
        }
    }

    fun close() {
        session.getAndSet(null)?.let { end(it, CoreCallException("unavailable", "the session was closed")) }
    }

    private fun reportFailure(
        method: String,
        error: Throwable?,
    ) {
        if (error != null) log("$method failed: ${error.cause?.message ?: error.message}")
    }

    /** Registers before reading [Session.ended], so an end racing the call either settles it or is seen here. */
    private fun begin(
        method: String,
        params: Any?,
        onLost: (() -> Unit)? = null,
        onResult: ((Session, Long, JsonObject) -> Unit)? = null,
    ): Call {
        val id = ids.incrementAndGet()
        val future = CompletableFuture<JsonElement?>()
        val live =
            try {
                ensureReady()
            } catch (error: CoreCallException) {
                future.completeExceptionally(error)
                return Call(id, null, future)
            }
        val frame = envelope(id, method, params)
        if (frame.size > live.maxMessage) {
            val reason = "$method is ${frame.size} bytes, more than the ${live.maxMessage} the core takes"
            future.completeExceptionally(CoreCallException("payload_too_large", reason))
            return Call(id, null, future)
        }
        live.pending[id] = Pending(future, onResult)
        onLost?.let { live.endings[id] = it }
        future.whenComplete { _, _ -> live.pending.remove(id) }
        if (live.ended.get() || !transport.send(live.handle, frame)) {
            lost(live)
            return Call(id, null, future)
        }
        return Call(id, live, future)
    }

    private fun notify(
        live: Session,
        method: String,
        params: Any?,
    ) {
        if (live.ended.get()) return
        val message = JsonObject()
        message.addProperty("jsonrpc", "2.0")
        message.addProperty("method", method)
        message.add("params", gson.toJsonTree(params))
        if (!transport.send(live.handle, gson.toJson(message).toByteArray())) lost(live)
    }

    private fun envelope(
        id: Long,
        method: String,
        params: Any?,
    ): ByteArray {
        val message = JsonObject()
        message.addProperty("jsonrpc", "2.0")
        message.addProperty("id", id)
        message.addProperty("method", method)
        if (params != null) message.add("params", gson.toJsonTree(params))
        return gson.toJson(message).toByteArray()
    }

    /** Only openers wait on each other here: a session's end must not wait out another's hello. */
    private fun ensureReady(): Session {
        session.get()?.let { return it }
        synchronized(lock) {
            session.get()?.let { return it }
            val opening = Session()
            val opened =
                try {
                    transport.open(
                        object : FrameReceiver {
                            override fun onFrame(frame: ByteArray) = this@CoreClient.onFrame(opening, frame)

                            override fun onClosed() {
                                // Native release owns the close, even if open has not returned yet.
                                if (!opening.ended.getAndSet(true)) lost(opening)
                            }
                        },
                    )
                } catch (error: Exception) {
                    throw CoreCallException("unavailable", "the core did not open a session: ${error.message}", error)
                }
            if (opened == 0L) throw CoreCallException(CoreCallException.NOT_RUNNING, "the core is not running")
            opening.handle = opened
            val id = ids.incrementAndGet()
            val hello = CompletableFuture<JsonElement?>()
            opening.pending[id] = Pending(hello)
            val greeting =
                mapOf(
                    "protocol" to mapOf("min" to PROTOCOL_VERSION, "max" to PROTOCOL_VERSION),
                    "client" to mapOf("name" to clientName, "version" to clientVersion),
                )
            try {
                check(!opening.ended.get() && transport.send(opened, envelope(id, "core.hello", greeting))) {
                    "the core refused the session"
                }
                val greeted = hello.get(timeoutMillis, TimeUnit.MILLISECONDS) as? JsonObject
                val limit = greeted?.getAsJsonObject("limits")?.get("maxMessage")
                opening.maxMessage = checkNotNull(limit) { "the hello names no message limit" }.asLong
            } catch (error: Exception) {
                val failure = CoreCallException("unavailable", "the core did not greet: ${error.message}", error)
                end(opening, failure)
                throw failure
            }
            session.set(opening)
            return opening
        }
    }

    private fun lost(live: Session) {
        session.compareAndSet(live, null)
        end(live, CoreCallException("unavailable", "the session was lost"))
    }

    /** Settles what waits on [live]; a second call settles only what registered since the first. */
    private fun end(
        live: Session,
        error: CoreCallException,
    ) {
        if (live.ended.compareAndSet(false, true)) transport.close(live.handle)
        live.pending.values.toList().forEach { it.result.completeExceptionally(error) }
        live.watches.clear()
        live.endings.keys.toList().forEach { live.endings.remove(it)?.invoke() }
    }

    private fun onFrame(
        live: Session,
        bytes: ByteArray,
    ): Boolean {
        val message =
            try {
                JsonParser.parseString(String(bytes, Charsets.UTF_8)).asJsonObject
            } catch (error: Exception) {
                log("an unreadable message from the core: ${error.message}")
                return true
            }
        val id = message.get("id")
        when {
            id != null && !id.isJsonNull -> answer(live, id.asLong, message)
            message.get("method")?.asString == "\$/event" -> event(live, message.getAsJsonObject("params"))
            message.get("error") is JsonObject -> {
                val error = failure(message.getAsJsonObject("error"))
                log("the core refused a message it could not tie to a call: ${error.message}")
            }
        }
        return true
    }

    private fun answer(
        live: Session,
        id: Long,
        message: JsonObject,
    ) {
        val entry = live.pending[id] ?: return
        val error = message.getAsJsonObject("error")
        if (error != null) {
            entry.result.completeExceptionally(failure(error))
            return
        }
        val result = message.get("result")
        try {
            if (result != null && result.isJsonObject) entry.onResult?.invoke(live, id, result.asJsonObject)
            entry.result.complete(result)
        } catch (error: Exception) {
            entry.result.completeExceptionally(CoreCallException(null, error.message.orEmpty(), error))
        }
    }

    private fun event(
        live: Session,
        params: JsonObject,
    ) {
        val sub = params.get("sub").asLong
        if (params.get("resync")?.asBoolean == true) {
            live.watches.remove(sub)?.let { live.endings.remove(it.callId)?.invoke() }
            return
        }
        val data = params.get("data") ?: return
        live.watches[sub]?.onBatch?.invoke(data)
    }

    private fun failure(error: JsonObject): CoreCallException {
        val data = error.getAsJsonObject("data")
        val kind = data?.get("kind")?.asString
        val issue =
            data
                ?.getAsJsonArray("issues")
                ?.firstOrNull()
                ?.asJsonObject
                ?.get("message")
                ?.asString
        val state = data?.get("state")?.takeIf { it.isJsonPrimitive }?.asString
        return CoreCallException(kind, issue ?: error.get("message")?.asString.orEmpty(), state = state)
    }
}
