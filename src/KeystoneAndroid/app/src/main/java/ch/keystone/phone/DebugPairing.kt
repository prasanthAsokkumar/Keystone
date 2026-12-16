package ch.keystone.phone

import android.content.Context
import android.content.Intent
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import ch.keystone.phone.core.Link
import ch.keystone.phone.core.PairingCode
import java.net.InetAddress

/**
 * The emulator doesn't hear the Mac's Bonjour. A debug build can say where the Mac is, and then finds it the usual way:
 * `adb shell am start -n ch.keystone.phone/.MainActivity --es name <service> --ei port <port> [--es pair <code>]`.
 */
object DebugPairing {
    fun start(context: Context, intent: Intent, store: PhoneStore) {
        if (!BuildConfig.TEST_PAIRING) return
        val code = intent.getStringExtra("pair")
        val name = intent.getStringExtra("name") ?: code?.let(PairingCode::from)?.service ?: return
        val port = intent.getIntExtra("port", 0)
        if (port > 0 && Build.VERSION.SDK_INT >= 36) {
            val info = NsdServiceInfo().apply {
                serviceName = name; serviceType = Link.SERVICE_TYPE; this.port = port
                hostAddresses = listOf(InetAddress.getByName("10.0.2.2"))
            }
            context.getSystemService(NsdManager::class.java).registerService(info, NsdManager.PROTOCOL_DNS_SD, object : NsdManager.RegistrationListener {
                override fun onServiceRegistered(info: NsdServiceInfo) {}
                override fun onRegistrationFailed(info: NsdServiceInfo, code: Int) { android.util.Log.w("keystone", "registration $code") }
                override fun onServiceUnregistered(info: NsdServiceInfo) {}
                override fun onUnregistrationFailed(info: NsdServiceInfo, code: Int) {}
            })
        }
        if (code != null && !store.isPaired) store.pair(code)
    }
}
