package win.huarun.huarunwin

import android.content.Intent
import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import androidx.core.content.ContextCompat

class ProxyApplication : com.follow.clash.FlClashApplication() {
    override val embedded: Boolean get() = true
}

class MainActivity : com.follow.clash.MainActivity() {
    private var installer: ApkInstaller? = null
    private var installerChannel: MethodChannel? = null
    private var incoming: IncomingApks? = null
    private var incomingChannel: MethodChannel? = null
    private var downloadChannel: MethodChannel? = null
    private var copies: DownloadCopies? = null
    private var copiesChannel: MethodChannel? = null
    private var openDownloads = false
    private var openProxy = false
    private var proxyNavigation: MethodChannel? = null
    private var webLinks: MethodChannel? = null

    private fun openWebLink(url: String): Boolean = try {
        val uri = Uri.parse(url).normalizeScheme()
        // Only take the destination from intent: links. Never forward a page's
        // action, component, selector, extras or permission flags.
        val target = if (uri.scheme == "intent") {
            Intent.parseUri(uri.toString(), Intent.URI_INTENT_SCHEME)
        } else {
            null
        }
        val data = if (target == null) uri else target.data
        if (data?.scheme.isNullOrEmpty()) {
            false
        } else {
            startActivity(
                Intent(Intent.ACTION_VIEW, data)
                    .addCategory(Intent.CATEGORY_BROWSABLE)
                    .setPackage(target?.`package`),
            )
            true
        }
    } catch (_: Exception) {
        false
    }

    private fun opensProxy(intent: Intent): Boolean =
        intent.action == "$packageName.OPEN_PROXY" ||
            intent.action == "android.service.quicksettings.action.QS_TILE_PREFERENCES" ||
            (intent.action == Intent.ACTION_VIEW && intent.data?.host == "install-config" &&
                intent.data?.scheme in setOf("clash", "clashmeta", "flclash"))

    override fun onCreate(savedInstanceState: Bundle?) {
        openProxy = savedInstanceState == null && opensProxy(intent) &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
        super.onCreate(savedInstanceState)
        if (!opensProxy(intent)) incoming?.accept(intent)
        openDownloads = intent.action == DownloadForegroundService.OPEN
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (opensProxy(intent)) {
            proxyNavigation?.invokeMethod("open", null)
        } else {
            incoming?.accept(intent)
        }
        if (intent.action == DownloadForegroundService.OPEN) {
            downloadChannel?.invokeMethod("openDownloads", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        webLinks = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "win.huarun/web_links")
        webLinks?.setMethodCallHandler { call, result ->
            if (call.method == "open") {
                result.success(openWebLink(call.arguments as String))
            } else {
                result.notImplemented()
            }
        }
        proxyNavigation = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "win.huarun/flclash")
        proxyNavigation?.setMethodCallHandler { call, result ->
            if (call.method == "consumeOpen") {
                result.success(openProxy)
                openProxy = false
            } else {
                result.notImplemented()
            }
        }
        installerChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "win.huarun/installer",
        )
        installer = ApkInstaller(this) { file, stage ->
            installerChannel?.invokeMethod("installProgress", mapOf("package" to file, "stage" to stage))
        }
        installerChannel?.setMethodCallHandler(installer)
        incomingChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "win.huarun/incoming_apks")
        incoming = IncomingApks(this) { incomingChannel?.invokeMethod("pendingApksChanged", null) }
        incomingChannel?.setMethodCallHandler(incoming)
        copiesChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "win.huarun/download_copies")
        copies = DownloadCopies(this)
        copiesChannel?.setMethodCallHandler(copies)
        downloadChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "win.huarun/download_foreground")
        DownloadForegroundService.onStopped = { downloadChannel?.invokeMethod("downloadsStopped", it) }
        downloadChannel?.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "consumeOpen" -> { result.success(openDownloads); openDownloads = false }
                    "stop" -> {
                        DownloadForegroundService.stop(this)
                        result.success(null)
                    }
                    "start", "update" -> {
                        val service = Intent(this, DownloadForegroundService::class.java)
                            .putExtra("count", call.argument<Number>("count")?.toInt() ?: 0)
                            .putExtra("copyingOnly", call.argument<Boolean>("copyingOnly") == true)
                            .putExtra("received", call.argument<Number>("received")?.toLong() ?: 0)
                            .putExtra("total", call.argument<Number>("total")?.toLong() ?: 0)
                            .putExtra("name", call.argument<String>("name"))
                        if (call.method == "start") {
                            ContextCompat.startForegroundService(this, service)
                            val preferences = getSharedPreferences("download-notifications", MODE_PRIVATE)
                            if (Build.VERSION.SDK_INT >= 33 && !preferences.getBoolean("requested", false) &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                preferences.edit().putBoolean("requested", true).apply()
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1201)
                            }
                        } else if (DownloadForegroundService.active) startService(service)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("download_service", "无法启动后台下载，请返回应用后重试。", null)
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        installer?.onActivityResult(requestCode, resultCode, data)
        copies?.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        webLinks?.setMethodCallHandler(null)
        webLinks = null
        proxyNavigation?.setMethodCallHandler(null)
        proxyNavigation = null
        DownloadForegroundService.stop(this)
        DownloadForegroundService.onStopped = null
        downloadChannel?.setMethodCallHandler(null)
        downloadChannel = null
        installerChannel?.setMethodCallHandler(null)
        installerChannel = null
        installer?.dispose()
        installer = null
        incomingChannel?.setMethodCallHandler(null)
        incomingChannel = null
        incoming?.dispose()
        incoming = null
        copiesChannel?.setMethodCallHandler(null)
        copiesChannel = null
        copies?.dispose()
        copies = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
