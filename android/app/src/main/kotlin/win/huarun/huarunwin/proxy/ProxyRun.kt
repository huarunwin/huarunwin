package win.huarun.huarunwin.proxy

import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.core.content.ContextCompat
import com.follow.clash.core.NativeCore
import com.follow.clash.core.engineRunning
import com.google.gson.JsonElement

/** Consent belongs to one request. A late activity result or service start cannot revive it. */
internal object ProxyRun {
    val main = Handler(Looper.getMainLooper())
    private val client get() = ProxyCore.client
    @Volatile private var ticket = 0L
    // One request spans several phases. A late snapshot must not roll back a newer phase.
    private var generation = 0L
    @Volatile private var phase = "off"
    private var started = 0L
    private var message: String? = null
    private var service: ProxyVpnService? = null
    // Created and retrieved on the core worker. Watch callbacks share the same counter.
    private var meter: DailyTraffic? = null
    fun traffic(context: Context) = meter ?: DailyTraffic(
        context.getSharedPreferences("proxy-usage", Context.MODE_PRIVATE)
    ).also { meter = it }
    private var faults: AutoCloseable? = null
    private var trafficWatch: AutoCloseable? = null
    var listener: (() -> Unit)? = null
    val active get() = phase == "on"
    val transitioning get() = phase != "off" && !active

    fun state() = mapOf(
        "phase" to phase, "message" to message, "vpn" to ProxyCore.vpn,
        "elapsed" to if (active) (SystemClock.elapsedRealtime() - started) / 1000 else 0L,
        "generation" to generation,
    )

    private fun update(value: String, reason: String? = null) {
        generation++
        phase = value
        message = reason
        listener?.invoke()
    }

    fun request(): Long {
        check(phase == "off" && ProxyCore.configured)
        ticket++
        update("permission")
        return ticket
    }

    fun cancelPermission(request: Long, reason: String? = null) {
        if (request != ticket || phase != "permission") return
        ticket++
        update("off", reason)
    }

    fun approved(context: Context, request: Long) {
        if (request != ticket || phase != "permission") return
        try {
            check(!ProxyCore.vpn || VpnService.prepare(context) == null)
            update("starting")
            ContextCompat.startForegroundService(context,
                Intent(context, ProxyVpnService::class.java).putExtra("ticket", request))
            main.postDelayed({
                if (ticket == request && phase == "starting") stop("代理启动超时")
            }, 30_000)
        } catch (_: Exception) {
            stop("系统未允许启动代理，请回到应用重试")
        }
    }

    fun attach(owner: ProxyVpnService, request: Long): Boolean {
        if (ticket != request || phase != "starting") return false
        service = owner
        ProxyCore.worker.execute {
            try {
                if (request != ticket) return@execute
                ProxyCore.start()
                if (request != ticket) return@execute
                if (ProxyCore.vpn) owner.openTunnel()
                if (request != ticket) return@execute
                val fail = {
                    main.post { if (request == ticket) stop("代理服务已中断") }
                    Unit
                }
                val checkStatus = { data: JsonElement ->
                    val status = data.asJsonObject
                    if (status["state"].asString != "running" ||
                        (status.getAsJsonArray("faults")?.size() ?: 0) != 0) fail()
                }
                faults = client.watch("engine.state", emptyMap<String, Any>(),
                    onLost = fail, onSnapshot = checkStatus, onEvent = checkStatus)
                val meter = traffic(owner.applicationContext)
                val sample = { data: JsonElement ->
                    if (ticket == request) meter.record(data)
                }
                trafficWatch = client.watch("traffic.watch", mapOf("intervalMs" to 1000),
                    onLost = fail, onSnapshot = sample, onEvent = sample)
                main.post {
                    if (request == ticket && service === owner) {
                        started = SystemClock.elapsedRealtime()
                        update("on")
                        owner.connected()
                    }
                }
            } catch (_: Exception) {
                main.post { if (ticket == request) stop("代理启动失败，请检查配置、端口或 VPN 授权") }
            }
        }
        return true
    }

    fun detached(owner: ProxyVpnService) {
        main.post {
            if (owner === service) stop("系统已撤销或停止代理")
        }
    }

    fun refreshNotification() {
        if (active) service?.connected()
        if (phase == "uncertain") service?.disconnectFailed()
    }

    fun stop(reason: String? = null) {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            main.post { stop(reason) }
            return
        }
        if (phase == "off" || phase == "stopping") return
        if (phase == "permission") {
            cancelPermission(ticket, reason)
            return
        }
        ++ticket
        val owner = service
        service = null
        update("stopping", reason)
        ProxyCore.worker.execute {
            runCatching { trafficWatch?.close() }
            trafficWatch = null
            runCatching { meter?.finish() }
            runCatching { faults?.close() }
            faults = null
            if (ProxyCore.vpn) runCatching { client.callIfRunning("tun.stop") }
            val stopped = runCatching { client.callIfRunning("engine.stop") }.isSuccess ||
                runCatching { !client.engineRunning() }.getOrDefault(false)
            if (stopped && ProxyCore.vpn) runCatching { NativeCore.setPlatformHost(null) }
            main.post {
                if (stopped) {
                    owner?.finish()
                    update("off", reason)
                } else {
                    service = owner
                    owner?.disconnectFailed()
                    update("uncertain", "未能确认内核停止，请重试断开或检查系统 VPN 状态")
                }
            }
        }
    }
}
