package ch.keystone.phone

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.hardware.biometrics.BiometricManager.Authenticators
import android.hardware.biometrics.BiometricPrompt
import android.os.CancellationSignal
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.edit
import androidx.lifecycle.ViewModel

/** Fingerprint, face or the phone's screen lock before anything shows, each time Keystone comes back. */
class PhoneLock : ViewModel() {
    var isLocked by mutableStateOf(true); private set
    private var isAsking = false
    /** Asked by itself once per return; after Cancel only the button asks, or the question would come back forever. */
    private var asksByItself = true

    private fun settings(context: Context) = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
    fun isOn(context: Context) = !settings(context).getBoolean("lockOff", false)
    /** A phone without a screen lock has nothing to ask for. */
    fun isPossible(context: Context) = context.getSystemService(KeyguardManager::class.java).isDeviceSecure

    /** The question itself can cover Keystone; that isn't leaving. */
    fun left() { if (!isAsking) { isLocked = true; asksByItself = true } }
    fun justPaired() { isLocked = false }

    fun cameBack(activity: Activity) {
        if (!asksByItself) return
        asksByItself = false
        unlock(activity)
    }

    fun unlock(activity: Activity) {
        if (!isLocked) return
        if (!isOn(activity) || !isPossible(activity)) isLocked = false else ask(activity, R.string.open_keystone) { isLocked = false }
    }

    /** Turning it off needs the same proof as getting in. */
    fun set(on: Boolean, activity: Activity, changed: () -> Unit) {
        fun save() { settings(activity).edit { putBoolean("lockOff", !on) }; changed() }
        if (on) save() else ask(activity, R.string.turn_off_lock, ::save)
    }

    private fun ask(activity: Activity, title: Int, confirmed: () -> Unit) {
        if (isAsking) return
        isAsking = true
        BiometricPrompt.Builder(activity).setTitle(activity.getString(title))
            .setAllowedAuthenticators(Authenticators.BIOMETRIC_WEAK or Authenticators.DEVICE_CREDENTIAL).build()
            .authenticate(CancellationSignal(), activity.mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) { isAsking = false; confirmed() }
                override fun onAuthenticationError(code: Int, text: CharSequence) { isAsking = false }
            })
    }
}
