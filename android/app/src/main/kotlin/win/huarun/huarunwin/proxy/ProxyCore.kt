package win.huarun.huarunwin.proxy

import android.content.Context
import android.os.Build
import androidx.core.util.AtomicFile
import com.follow.clash.core.CoreClient
import com.follow.clash.core.NativeCore
import com.follow.clash.core.engineRunning
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/** File and control operations run on one worker. Probes never hold up VPN shutdown. */
internal object ProxyCore {
    val worker = Executors.newSingleThreadExecutor()
    val client = CoreClient(NativeCore, clientName = "huarunwin")
    private lateinit var home: File
    private var loaded = false
    @Volatile private var document: JsonObject? = null
    private var unreadableDigest: ByteArray? = null
    // No writes before a successful read, including after an I/O error or a
    // downgrade that encounters a newer file format.
    private var storeWritable = false
    val configured get() = document?.current() != null
    val vpn get() = document?.get("vpn")?.asBoolean ?: true

    fun init(context: Context, observeNetwork: Boolean = true) {
        if (loaded) return
        home = File(context.noBackupFilesDir, "proxy/core").apply { mkdirs() }
        // An interrupted import may have left the worker's private scratch file.
        for (name in listOf("selected.yaml", "subscription.txt")) File(home, name).delete()
        NativeCore.load()
        client.call("core.init", mapOf("home" to home.absolutePath, "sdkInt" to Build.VERSION.SDK_INT))
        if (observeNetwork) ProxyNetwork(context.applicationContext).start()
        loaded = true
    }

    private fun JsonObject.current(): JsonObject? {
        val id = get("selected")?.takeUnless { it.isJsonNull }?.asString ?: return null
        return getAsJsonArray("profiles").first { it.asJsonObject["id"].asString == id }.asJsonObject
    }

    private fun store() = AtomicFile(File(home.parentFile, "profiles.json"))

    private fun digest(bytes: ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes)

    fun restore(): Map<String, Any?> {
        storeWritable = false
        unreadableDigest = null
        val file = store()
        // AtomicFile.openRead also recovers the previous generation's .bak.
        val exists = file.baseFile.exists() || File(file.baseFile.path + ".bak").exists()
        if (document == null && exists) {
            val bytes = file.readFully() // I/O errors can be retried, never offer to erase them.
            val saved = try {
                val value = JsonParser.parseString(bytes.decodeToString(throwOnInvalidSequence = true)).asJsonObject
                if (value["itemsVersion"]?.toString() != "1") return mapOf("unsupported" to true)
                val profiles = value.getAsJsonArray("profiles")
                check(value["mode"].asString in listOf("global", "rule", "direct"))
                check(value["vpn"].asJsonPrimitive.isBoolean)
                val ids = mutableSetOf<String>()
                for (item in profiles) {
                    val entry = item.asJsonObject
                    check(entry["id"].asJsonPrimitive.isString && ids.add(entry["id"].asString))
                    check(entry["name"].asJsonPrimitive.isString && entry["updated"].asJsonPrimitive.isNumber)
                    check(entry["updated"].asString.toLong() in -8640000000000000L..8640000000000000L)
                    check(entry["picks"].asJsonObject.entrySet().all { it.value.asJsonPrimitive.isString })
                    entry["quota"]?.takeUnless { it.isJsonNull }?.let { quota ->
                        check(quota.asJsonObject.entrySet().all {
                            it.value.asJsonPrimitive.isNumber && it.value.asString.toLong() >= 0
                        })
                    }
                    entry["url"]?.takeUnless { it.isJsonNull }?.let { check(it.asJsonPrimitive.isString) }
                    check(entry["body"].asJsonObject["proxies"].isJsonArray)
                }
                value["selected"]?.takeUnless { it.isJsonNull }?.let { check(it.asJsonPrimitive.isString) }
                check((value.current() == null) == (profiles.size() == 0))
                value
            } catch (_: Exception) {
                unreadableDigest = digest(bytes)
                return mapOf("damaged" to true)
            }
            try {
                apply(saved)
            } catch (_: Exception) {
                // Keep the list editable, but never authorize start with a rejected selection.
                storeWritable = true
                return mapOf("document" to saved.toString(), "inactive" to true)
            }
            document = saved
        }
        val snapshot = mapOf("document" to document?.toString(), "groups" to groups())
        storeWritable = true
        return snapshot
    }

    /** Explicit recovery only for the same damaged bytes shown to the user. */
    fun discardDamaged() {
        check(document == null && !ProxyRun.active && !ProxyRun.transitioning)
        val previous = checkNotNull(unreadableDigest)
        check(previous.contentEquals(digest(store().readFully())))
        persist("""{"itemsVersion":1,"profiles":[],"selected":null,"mode":"rule","vpn":true}""")
        unreadableDigest = null
    }

    /** Only normalized data with host-controlled listeners reaches config.apply. */
    private fun apply(next: JsonObject, profile: JsonObject? = next.current(), validateOnly: Boolean = false) {
        if (profile == null) {
            check(!ProxyRun.active)
            if (configured) {
                client.call("config.apply", mapOf("source" to mapOf("fallback" to mapOf("reason" to "no profile"))))
            }
            return
        }
        val config = profile.getAsJsonObject("body").deepCopy()
        config.addProperty("mode", next["mode"].asString)
        config.addProperty("mixed-port", if (next["vpn"].asBoolean) 0 else LOCAL_PORT)
        config.addProperty("allow-lan", false)
        config.addProperty("bind-address", "127.0.0.1")
        val path = File(home, "selected.yaml")
        try {
            path.writeText(config.toString())
            val reference = mapOf("path" to path.absolutePath)
            val validation = client.call("config.validate", mapOf("profile" to reference))!!.asJsonObject
            require(validation.getAsJsonArray("issues").size() == 0)
            if (validateOnly) return
            val whole = mapOf(
                "path" to path.absolutePath,
                "selection" to profile.getAsJsonObject("picks"),
                "host" to mapOf("externalController" to "", "secret" to ""),
                "options" to mapOf("skipCertVerify" to false, "mitmCapture" to false),
            )
            // The first load can include data initialization. The host's ordinary
            // request deadline is shorter than FlClash's async apply deadline.
            client.call("config.apply", mapOf("source" to mapOf("whole" to whole)), 90_000)
            checkSettings(next)
        } finally {
            path.delete()
        }
    }

    private fun checkSettings(value: JsonObject) {
        val general = client.call("config.general")!!.asJsonObject
        check(general["fellBack"]?.asBoolean != true)
        check(general["mode"].asString == value["mode"].asString)
        check(!general["allowLan"].asBoolean)
        check(general["mixedPort"].asInt == (if (value["vpn"].asBoolean) 0 else LOCAL_PORT))
        check(listOf("port", "socksPort", "redirPort", "tproxyPort").all { general[it].asInt == 0 })
    }

    private fun validateInactive(next: JsonObject, old: JsonObject) {
        check(next.current() == old.current() && next["vpn"] == old["vpn"] && next["mode"] == old["mode"])
        val previous = old.getAsJsonArray("profiles").associate { it.asJsonObject["id"].asString to it }
        for (item in next.getAsJsonArray("profiles")) {
            val profile = item.asJsonObject
            if (profile != previous[profile["id"].asString]) apply(next, profile, validateOnly = true)
        }
    }

    fun convert(input: String): String {
        val file = File(home, "subscription.txt")
        try {
            file.writeText(input)
            val params = mapOf("profile" to mapOf("path" to file.absolutePath))
            return client.call("convert.subscription", params).toString()
        } finally {
            file.delete()
        }
    }

    private fun persist(value: String) {
        val file = store()
        val stream = file.startWrite()
        try {
            stream.write(value.toByteArray())
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
    }

    /** Roll back both the runtime and saved selection if an apply or disk write fails. */
    fun change(data: String, operation: String, group: String?): String? {
        check(storeWritable && !ProxyRun.transitioning && unreadableDigest == null)
        val next = JsonParser.parseString(data).asJsonObject
        require(next["itemsVersion"]?.toString() == "1")
        val old = document
        val current = next.current()
        if (ProxyRun.active) {
            check(current != null && next["vpn"].asBoolean == vpn)
        }
        try {
            when (operation) {
                "mode" -> if (current != null) {
                    client.call("config.patch", mapOf("mode" to next["mode"].asString))
                    checkSettings(next)
                }
                "pick" -> {
                    val name = requireNotNull(group)
                    val proxy = requireNotNull(current).getAsJsonObject("picks")[name].asString
                    client.call("proxy.select", mapOf("group" to name, "proxy" to proxy))
                }
                "save" -> validateInactive(next, requireNotNull(old))
                "apply" -> apply(next)
                else -> error("Unknown change")
            }
            val groups = if (current != null) readGroups() else null
            persist(data)
            document = next
            return groups
        } catch (failure: Exception) {
            if (operation != "save") {
                runCatching {
                    if (old?.current() != null) apply(old)
                    else client.call("config.apply", mapOf("source" to mapOf("fallback" to mapOf("reason" to "rollback"))))
                }.onFailure { ProxyRun.stop("配置恢复失败，已停止代理") }
            }
            throw failure
        }
    }

    private fun readGroups() = client.call("proxy.groups").toString()
    fun groups() = if (configured) readGroups() else null

    fun start() {
        check(configured)
        checkSettings(requireNotNull(document))
        if (!client.engineRunning()) client.call("engine.start")
        val status = client.snapshot("engine.state", emptyMap())!!.getAsJsonObject("snapshot")
        check(status["state"].asString == "running" && (status.getAsJsonArray("faults")?.size() ?: 0) == 0)
    }

    fun metrics(includeConnections: Boolean = false): String? = if (configured) {
        // The default response has RSS. Only detail includes connections.open.
        val params = if (includeConnections) mapOf("view" to "detail") else emptyMap()
        client.call("core.stats", params, 3000).toString()
    } else null

    fun connections(): String {
        val result = client.snapshot("connection.watch", mapOf("counters" to false))
        return result!!.getAsJsonObject("snapshot").getAsJsonArray("connections").toString()
    }

    const val LOCAL_PORT = 7890
}
