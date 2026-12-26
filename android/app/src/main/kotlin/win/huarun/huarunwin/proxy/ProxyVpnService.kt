package win.huarun.huarunwin.proxy

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.InetAddresses
import android.net.VpnService
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.annotation.RequiresApi
import com.follow.clash.core.NativeCore
import com.follow.clash.core.PlatformHost
import win.huarun.huarunwin.MainActivity
import java.net.InetSocketAddress
import java.net.URI

class ProxyVpnService : VpnService() {
    private val connectivity by lazy { getSystemService(ConnectivityManager::class.java) }
    private var admitted = false

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "代理服务", NotificationManager.IMPORTANCE_LOW),
            )
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP) {
            if (admitted) ProxyRun.stop() else stopSelf(startId)
            return START_NOT_STICKY
        }
        if (admitted) return START_NOT_STICKY
        val request = intent?.getLongExtra("ticket", -1) ?: -1
        try {
            ServiceCompat.startForeground(this, ID, notification("正在连接"),
                if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0)
            admitted = ProxyRun.attach(this, request)
            if (!admitted) finish()
        } catch (_: Exception) {
            ProxyRun.stop("无法启动代理前台服务")
            finish()
        }
        return START_NOT_STICKY
    }

    private fun notification(text: String): Notification {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val open = PendingIntent.getActivity(this, ID,
            Intent(this, MainActivity::class.java).setAction(OPEN).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), flags)
        val stop = PendingIntent.getService(this, ID, Intent(this, javaClass).setAction(STOP), flags)
        return NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentTitle("华润赢 · 代理").setContentText(text)
            .setOngoing(true).setOnlyAlertOnce(true).setContentIntent(open)
            .addAction(0, "断开", stop).build()
    }

    internal fun connected() {
        val label = if (ProxyCore.vpn) "VPN 已连接" else "本机代理已启动"
        runCatching { getSystemService(NotificationManager::class.java).notify(ID, notification(label)) }
    }

    internal fun disconnectFailed() {
        runCatching { getSystemService(NotificationManager::class.java)
            .notify(ID, notification("未能确认断开，请重试")) }
    }

    @RequiresApi(29)
    private fun socketAddress(text: String): InetSocketAddress {
        val uri = URI("tcp://$text")
        val host = requireNotNull(uri.host).removeSurrounding("[", "]")
        return InetSocketAddress(InetAddresses.parseNumericAddress(host), uri.port)
    }

    // Keep the Android addresses, MTU and inherited descriptor in sync with tun.start.
    internal fun openTunnel() {
        check(prepare(this) == null)
        val builder = Builder().setSession("华润赢").setMtu(MTU).setBlocking(false)
            .addAddress(TUN, 30).addDnsServer(DNS).addRoute("0.0.0.0", 0)
        if (Build.VERSION.SDK_INT >= 29) builder.setMetered(false)
        NativeCore.setPlatformHost(object : PlatformHost {
            override fun protect(fd: Int) =
                runCatching { this@ProxyVpnService.protect(fd) }.getOrDefault(false)

            override fun resolveUid(protocol: Int, source: String, target: String): Int {
                if (Build.VERSION.SDK_INT < 29) return -1
                return runCatching {
                    connectivity.getConnectionOwnerUid(protocol, socketAddress(source), socketAddress(target))
                }.getOrDefault(-1)
            }

            override fun resolvePackage(uid: Int) = runCatching {
                packageManager.getPackagesForUid(uid)?.firstOrNull().orEmpty()
            }.getOrDefault("")
        })
        val handle = checkNotNull(builder.establish()).use { NativeCore.adoptFd(it.detachFd()) }
        check(handle != 0L)
        ProxyCore.client.call("tun.start", mapOf(
            "source" to mapOf("kind" to "inherited", "handle" to handle),
            "mtu" to MTU, "address" to listOf("$TUN/30"), "dns" to listOf("0.0.0.0"),
        ))
    }

    internal fun finish() {
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onRevoke() { ProxyRun.detached(this) }

    override fun onDestroy() {
        ProxyRun.detached(this)
        super.onDestroy()
    }

    companion object {
        internal const val OPEN = "win.huarun.huarunwin.OPEN_PROXY"
        private const val ID = 3207
        private const val CHANNEL = "proxy-connection"
        private const val STOP = "win.huarun.huarunwin.STOP_PROXY"
        private const val MTU = 1500
        private const val TUN = "198.18.0.1"
        private const val DNS = "198.18.0.2"
    }
}
