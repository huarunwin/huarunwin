package win.huarun.huarunwin.proxy

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.VpnService
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.net.NetworkInterface
import java.util.Collections
import java.util.concurrent.CompletableFuture
import java.util.concurrent.Executors

/** A bounded set of operations. Never expose arbitrary Core RPC or return raw config errors. */
internal class ProxyChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val app = activity.applicationContext
    private val channel = MethodChannel(messenger, "win.huarun/proxy")
    private var choosing: MethodChannel.Result? = null
    private var pending: Long? = null
    private var disposed = false
    private var requestedStart = false
    private var notificationGranted = canNotify()
    private var opened = activity.intent?.action == ProxyVpnService.OPEN
    private var attached = false
    private val notify: () -> Unit = {
        channel.invokeMethod("state", ProxyRun.state())
        if (requestedStart && ProxyRun.active) {
            requestedStart = false
            requestNotification()
        }
    }

    init {
        channel.setMethodCallHandler(::receive)
        ProxyRun.listener = notify
    }

    fun onNewIntent(intent: Intent) {
        if (intent.action != ProxyVpnService.OPEN) return
        if (attached) channel.invokeMethod("open", null) else opened = true
    }

    private fun canNotify() = Build.VERSION.SDK_INT < 33 ||
        activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    // Android drops notifications posted while POST_NOTIFICATIONS is denied.
    // Repost only on the transition to granted, including a grant in Settings.
    fun refreshNotificationPermission() {
        val granted = canNotify()
        if (!notificationGranted && granted) ProxyRun.refreshNotification()
        notificationGranted = granted
    }

    private fun requestNotification() {
        if (Build.VERSION.SDK_INT < 33 || activity.isFinishing || activity.isDestroyed) return
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) return
        val preferences = app.getSharedPreferences("download-notifications", Context.MODE_PRIVATE)
        if (preferences.getBoolean("requested", false)) return
        runCatching {
            activity.requestPermissions(arrayOf(permission), NOTIFICATIONS)
            preferences.edit().putBoolean("requested", true).apply()
        }
    }

    fun dispose() {
        disposed = true
        if (ProxyRun.listener === notify) ProxyRun.listener = null
        choosing = null
        pending?.let { ProxyRun.cancelPermission(it) }
        pending = null
        channel.setMethodCallHandler(null)
    }

    fun onActivityResult(code: Int, result: Int, data: Intent?) {
        if (code == PROFILE) {
            val completion = choosing ?: return
            choosing = null
            val uri = data?.data
            if (result != Activity.RESULT_OK || uri == null || uri.scheme != "content") {
                completion.success(null)
                return
            }
            // A remote document provider can take a long time to respond.
            // It must not delay a pending stop request or the traffic sampler.
            fileReader.execute {
                try {
                    val buffer = ByteArray(8192)
                    val bytes = ByteArrayOutputStream()
                    checkNotNull(app.contentResolver.openInputStream(uri)).use { input ->
                        while (true) {
                            val n = input.read(buffer)
                            if (n < 0) break
                            require(bytes.size() + n <= 4 * 1024 * 1024)
                            bytes.write(buffer, 0, n)
                        }
                    }
                    reply(completion, bytes.toByteArray())
                } catch (_: Exception) {
                    failure(completion, "file")
                }
            }
            return
        }
        if (code != PERMISSION) return
        val request = pending ?: return
        pending = null
        if (result == Activity.RESULT_OK) ProxyRun.approved(activity, request)
        else ProxyRun.cancelPermission(request, "未获得 VPN 授权")
    }

    private fun connect() {
        check(pending == null)
        val request = ProxyRun.request()
        requestedStart = true
        try {
            val permission = if (ProxyCore.vpn) VpnService.prepare(activity) else null
            if (permission == null) {
                ProxyRun.approved(activity, request)
            } else {
                pending = request
                activity.startActivityForResult(permission, PERMISSION)
            }
        } catch (_: Exception) {
            pending = null
            ProxyRun.cancelPermission(request, "无法请求 VPN 授权")
        }
    }

    private fun receive(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "file" -> {
                if (choosing != null) return failure(result, "file")
                try {
                    choosing = result
                    activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), PROFILE)
                } catch (_: Exception) {
                    choosing = null
                    failure(result, "file")
                }
            }
            "state" -> {
                attached = true
                result.success(ProxyRun.state() + ("open" to opened))
                opened = false
                activity.intent?.takeIf { it.action == ProxyVpnService.OPEN }?.action = null
            }
            "start" -> try {
                connect()
                result.success(ProxyRun.state())
            } catch (_: Exception) {
                result.error("busy", "请检查配置或等待上一次 VPN 请求结束", null)
            }
            "stop" -> {
                ProxyRun.stop()
                result.success(ProxyRun.state())
            }
            else -> ProxyCore.worker.execute {
                try {
                    ProxyCore.init(app)
                    val response = handle(call)
                    if (response is CompletableFuture<*>) {
                        response.whenComplete { data, error ->
                            if (error == null) reply(result, data.toString())
                            else failure(result, call.method)
                        }
                    } else reply(result, response)
                } catch (_: LinkageError) {
                    failure(result, "native")
                } catch (_: Exception) {
                    failure(result, call.method)
                }
            }
        }
    }

    private fun reply(result: MethodChannel.Result, data: Any?) {
        ProxyRun.main.post { if (!disposed) result.success(data) }
    }

    private fun failure(result: MethodChannel.Result, action: String) {
        val message = when (action) {
            "file" -> "读取失败，请选择不超过 4 MB 的文本配置"
            "native" -> "此安装包缺少兼容的代理内核"
            "restore" -> "无法载入代理服务或已保存的配置，请重试"
            "change" -> "未能应用配置，请检查节点、规则、可用空间或当前连接状态"
            "convert" -> "未识别到可用节点，请检查订阅格式"
            else -> "本次操作未完成，请重试"
        }
        ProxyRun.main.post { if (!disposed) result.error(action, message, null) }
    }

    private fun handle(call: MethodCall): Any? {
        val client = ProxyCore.client
        return when (call.method) {
            "restore" -> ProxyCore.restore() + ProxyRun.traffic(app).snapshot()
            "setUsage" -> ProxyRun.traffic(app).setRecording(call.arguments as Boolean)
            "clearUsage" -> ProxyRun.traffic(app).clearHistory()
            "discardDamaged" -> { ProxyCore.discardDamaged(); null }
            "convert" -> ProxyCore.convert(call.arguments as String)
            "change" -> ProxyCore.change(requireNotNull(call.argument("document")),
                requireNotNull(call.argument("operation")), call.argument("group"))
            "groups" -> ProxyCore.groups()
            "sample" -> mapOf(
                "stats" to ProxyCore.metrics(includeConnections = call.arguments == true),
            ) + ProxyRun.traffic(app).snapshot()
            "delay" -> client.callAsync("delay.test", mapOf("proxy" to call.arguments as String, "timeout" to 5000))
            "services" -> client.callAsync("probe.services",
                mapOf("proxy" to "", "names" to call.arguments, "timeout" to 8000))
            "exit" -> client.callAsync("probe.outboundIp", mapOf("proxy" to "", "timeout" to 8000,
                "urls" to listOf("https://www.cloudflare.com/cdn-cgi/trace")))
            "connections" -> ProxyCore.connections()
            "close" -> {
                val id = call.arguments as? String
                client.call("connection.close", if (id == null) mapOf("all" to true)
                    else mapOf("ids" to listOf(id.toBigInteger())))
                null
            }
            "releaseMemory" -> { client.call("core.releaseMemory"); null }
            "addresses" -> Collections.list(NetworkInterface.getNetworkInterfaces())
                .filter { it.isUp && !it.isLoopback && !it.isPointToPoint }
                .flatMap { Collections.list(it.inetAddresses) }
                .filter { !it.isLinkLocalAddress && !it.isLoopbackAddress }
                .mapNotNull { it.hostAddress }
            else -> error("Unknown operation")
        }
    }

    private companion object {
        val fileReader = Executors.newSingleThreadExecutor()
        const val PERMISSION = 3208
        const val PROFILE = 3209
        const val NOTIFICATIONS = 3210
    }
}
