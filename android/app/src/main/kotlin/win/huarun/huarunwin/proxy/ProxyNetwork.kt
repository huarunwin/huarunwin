// SPDX-License-Identifier: GPL-3.0-only
// Adapted 2026-12-27 from FlClash's NetworkObserver.kt. See assets/licenses/flclash.txt.
package win.huarun.huarunwin.proxy

import android.content.Context
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import java.net.Inet6Address
import java.net.InetAddress

/** DNS also serves validation, delay tests and rule downloads while the VPN is stopped. */
internal class ProxyNetwork(context: Context) : ConnectivityManager.NetworkCallback() {
    private val manager = context.getSystemService(ConnectivityManager::class.java)
    private val handler = Handler(HandlerThread("ProxyNetwork").apply { start() }.looper)
    private val links = linkedMapOf<Network, List<String>>()
    private var previous: Network? = null
    private var sent: List<String>? = null
    private val update = Runnable(::publish)

    fun start() {
        val request = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
            .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_RESTRICTED)
            .build()
        try {
            // Seed the resolver before the first callback, including when the first
            // operation is a profile that needs to fetch a GEOIP database.
            manager.activeNetwork?.let { network ->
                if (manager.getNetworkCapabilities(network)
                        ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN) == true) {
                    manager.getLinkProperties(network)?.let { links[network] = resolvers(it) }
                    publish()
                }
            }
            when {
                Build.VERSION.SDK_INT >= 31 -> manager.registerBestMatchingNetworkCallback(request, this, handler)
                Build.VERSION.SDK_INT >= 26 -> manager.registerNetworkCallback(request, this, handler)
                else -> manager.registerNetworkCallback(request, this)
            }
        } catch (error: Exception) {
            handler.looper.quitSafely()
            throw error
        }
    }

    override fun onLinkPropertiesChanged(network: Network, link: LinkProperties) {
        val current = resolvers(link)
        handler.post {
            links[network] = current
            schedule()
        }
    }

    override fun onLost(network: Network) {
        handler.post {
            links.remove(network)
            schedule()
        }
    }

    private fun schedule() {
        handler.removeCallbacks(update)
        handler.postDelayed(update, 200)
    }

    private fun publish() {
        val active = manager.activeNetwork?.takeIf { it in links }
        val network = active ?: links.keys.lastOrNull()
        val servers = links[network].orEmpty()
        if (sent == servers && network == previous) return
        val changed = previous != null && previous != network
        val delivered = runCatching {
            ProxyCore.client.send("network.update", mapOf(
                "dnsServers" to servers, "interfaceChanged" to changed,
            ))
        }.getOrDefault(false)
        if (!delivered) {
            handler.postDelayed(update, 1000)
            return
        }
        sent = servers
        previous = network
    }

    private fun resolvers(link: LinkProperties) = link.dnsServers.map(::dnsEndpoint).distinct()
}

internal fun dnsEndpoint(address: InetAddress): String {
    val host = requireNotNull(address.hostAddress).substringBefore('%')
    return if (address is Inet6Address) "[$host]:53" else "$host:53"
}
