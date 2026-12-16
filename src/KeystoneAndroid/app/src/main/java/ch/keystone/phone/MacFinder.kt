package ch.keystone.phone

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import ch.keystone.phone.core.Connection
import ch.keystone.phone.core.Link
import java.io.IOException
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Socket
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** The Mac isn't on this Wi-Fi, or Keystone isn't open on it. */
class MacNotFound : IOException("not found")

/** Finds the Mac on the Wi-Fi by its service name and connects to it. */
class MacFinder(private val context: Context) {
    private val nsd = context.getSystemService(NsdManager::class.java)
    private val networks = context.getSystemService(ConnectivityManager::class.java)

    suspend fun connect(service: String): Connection {
        // Many phones drop these answers to save power unless an app asks for them.
        val lock = context.applicationContext.getSystemService(WifiManager::class.java)?.createMulticastLock("keystone")
        lock?.acquire()
        val found = try { withTimeoutOrNull(10_000) { find(service) } } catch (_: IOException) { null } finally { lock?.release() }
        found ?: throw MacNotFound()
        return withContext(Dispatchers.IO) {
            for (address in addresses(found).sortedBy { it !is Inet4Address }) {
                val socket = Socket()
                try {
                    // By Wi-Fi also when the phone prefers mobile data, because the Wi-Fi has no internet.
                    wifi()?.let { runCatching { it.bindSocket(socket) } }
                    socket.connect(InetSocketAddress(address, found.port), 4_000)
                    return@withContext Connection(socket)
                } catch (_: IOException) { socket.close() }
            }
            throw MacNotFound()
        }
    }

    private suspend fun find(service: String): NsdServiceInfo {
        var running: NsdManager.DiscoveryListener? = null
        val info = suspendCancellableCoroutine { next ->
            val listener = object : NsdManager.DiscoveryListener {
                override fun onServiceFound(info: NsdServiceInfo) { if (info.serviceName == service && next.isActive) next.resume(info) }
                override fun onStartDiscoveryFailed(type: String, code: Int) { if (next.isActive) next.resumeWithException(IOException("discovery $code")) }
                override fun onStopDiscoveryFailed(type: String, code: Int) {}
                override fun onDiscoveryStarted(type: String) {
                    // Stopped here as well: before it started, it can't be.
                    if (!next.isActive) stop(this)
                }
                override fun onDiscoveryStopped(type: String) {}
                override fun onServiceLost(info: NsdServiceInfo) {}
            }
            next.invokeOnCancellation { stop(listener) }
            nsd.discoverServices(Link.SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
            running = listener
        }
        running?.let(::stop)
        return suspendCancellableCoroutine { next ->
            @Suppress("DEPRECATION") // Its successor needs Android 14.
            nsd.resolveService(info, object : NsdManager.ResolveListener {
                override fun onServiceResolved(info: NsdServiceInfo) { if (next.isActive) next.resume(info) }
                override fun onResolveFailed(info: NsdServiceInfo, code: Int) { if (next.isActive) next.resumeWithException(IOException("resolve $code")) }
            })
        }
    }

    private fun stop(listener: NsdManager.DiscoveryListener) { try { nsd.stopServiceDiscovery(listener) } catch (_: IllegalArgumentException) {} }

    @Suppress("DEPRECATION")
    private fun addresses(info: NsdServiceInfo): List<InetAddress> =
        if (Build.VERSION.SDK_INT >= 34) info.hostAddresses else listOfNotNull(info.host)

    @Suppress("DEPRECATION")
    private fun wifi(): Network? = networks.allNetworks.firstOrNull {
        networks.getNetworkCapabilities(it)?.run { hasTransport(NetworkCapabilities.TRANSPORT_WIFI) && !hasTransport(NetworkCapabilities.TRANSPORT_VPN) } == true
    }
}
