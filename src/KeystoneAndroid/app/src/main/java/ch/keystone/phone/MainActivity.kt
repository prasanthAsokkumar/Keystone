package ch.keystone.phone

import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import ch.keystone.phone.ui.KeystoneApp

/** Keystone on an Android phone (S-074): what the Mac sent, and what to send back. src/KeystoneMac/docs/PHONE-SYNC.md has the rules. */
class MainActivity : ComponentActivity() {
    private val store: PhoneStore by viewModels()
    private val lock: PhoneLock by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // Nothing of the household in the list of recent apps. Older phones can only do that together with screenshots.
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(false) else window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        setContent { KeystoneApp(store, lock) }
        if (savedInstanceState == null) DebugPairing.start(this, intent, store)
    }

    override fun onStart() {
        super.onStart()
        store.loadIfNeeded()
        if (store.isPaired) lock.cameBack(this)
        store.sync()
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) lock.left()
    }
}
