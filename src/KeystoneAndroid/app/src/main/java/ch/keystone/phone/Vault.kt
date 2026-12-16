package ch.keystone.phone

import android.content.Context
import android.os.Build
import android.os.ParcelFileDescriptor
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.system.Os
import android.util.AtomicFile
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * Where the phone keeps things: files encrypted with a key that only this phone's key store can open, outside every backup.
 * The store's own key wraps a file key, because it is too slow for a scan of many megabytes.
 */
class Vault(context: Context) {
    private val folder = File(context.noBackupFilesDir, "keystone")
    private val alias = "keystone"
    private var fileKey: SecretKey? = null

    private fun file(name: String) = File(folder, name)
    fun exists(name: String) = file(name).exists()
    fun names(folder: String): List<String> = file(folder).list()?.toList().orEmpty()
    fun remove(name: String) { file(name).deleteRecursively() }

    /** Throws an IOException when it can't be kept, like with no space left. */
    @Synchronized
    fun write(name: String, data: ByteArray) {
        val target = file(name)
        if (target.parentFile?.isDirectory != true && target.parentFile?.mkdirs() != true) throw IOException("no folder")
        val sealed = try { seal(key(), data) } catch (e: GeneralSecurityException) { throw IOException(e) }
        replace(target, sealed)
    }

    /** Null when there is none, or its key is gone (then nothing here can be read again). */
    @Synchronized
    fun read(name: String): ByteArray? = try {
        if (exists(name)) unseal(key(), file(name).readBytes()) else null
    } catch (_: GeneralSecurityException) { null } catch (_: IOException) { null }

    /** For viewers that want a file: one in memory, so nothing readable touches the storage. */
    fun open(data: ByteArray): ParcelFileDescriptor {
        val memory = Os.memfd_create("paper", 0)
        try {
            FileOutputStream(memory).write(data)
            return ParcelFileDescriptor.dup(memory)
        } finally { Os.close(memory) }
    }

    /** Everything of the household, gone from this phone. */
    @Synchronized
    fun wipe() {
        fileKey = null
        folder.deleteRecursively()
        KeyStore.getInstance("AndroidKeyStore").run { load(null); deleteEntry(alias) }
    }

    private fun replace(target: File, data: ByteArray) {
        val file = AtomicFile(target)
        val out = file.startWrite()
        try { out.write(data); file.finishWrite(out) } catch (e: IOException) { file.failWrite(out); throw e }
    }

    private fun key(): SecretKey {
        fileKey?.let { return it }
        val wrapped = file("key")
        val bytes = if (wrapped.exists()) unseal(storeKey(), wrapped.readBytes()) else {
            if (!folder.isDirectory && !folder.mkdirs()) throw IOException("no folder")
            ByteArray(32).also { SecureRandom().nextBytes(it); replace(wrapped, seal(storeKey(), it)) }
        }
        return SecretKeySpec(bytes, "AES").also { fileKey = it }
    }

    private fun storeKey(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).setKeySize(256)
            // Before Android 15 this could lock the key away for good on some phones.
            .setUnlockedDeviceRequired(Build.VERSION.SDK_INT >= 35)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run { init(spec); generateKey() }
    }

    private fun seal(key: SecretKey, data: ByteArray): ByteArray =
        Cipher.getInstance("AES/GCM/NoPadding").run { init(Cipher.ENCRYPT_MODE, key); iv + doFinal(data) }

    private fun unseal(key: SecretKey, data: ByteArray): ByteArray {
        if (data.size < 28) throw IOException("cut off")
        return Cipher.getInstance("AES/GCM/NoPadding").run { init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, data, 0, 12)); doFinal(data, 12, data.size - 12) }
    }
}
