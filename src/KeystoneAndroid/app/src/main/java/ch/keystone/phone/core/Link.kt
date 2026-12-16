package ch.keystone.phone.core

import java.io.DataInputStream
import java.io.IOException
import java.math.BigInteger
import java.net.Socket
import java.nio.ByteBuffer
import java.security.AlgorithmParameters
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPublicKeySpec
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyAgreement
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import kotlinx.serialization.Serializable

// How the phone and the Mac talk: docs/PHONE-SYNC.md in src/KeystoneMac, whose PhoneLink.swift this follows step by step.

class LinkException(message: String, cause: Throwable? = null) : IOException(message, cause)

object Link {
    const val VERSION = 1
    const val SERVICE_TYPE = "_keystone._tcp"
    const val MAX_HELLO = 1024
    const val MAX_FRAME = 64 * 1024 * 1024

    @Serializable
    data class Hello(val version: Int, val phone: String? = null, val key: String)

    /** One side's fresh key and what it sends first. */
    class Opening(phone: String? = null) {
        private val pair = KeyPairGenerator.getInstance("EC").apply { initialize(ECGenParameterSpec("secp256r1")) }.generateKeyPair()
        val frame: ByteArray = Json.encodeToString(Hello.serializer(), Hello(VERSION, phone, Base64.getEncoder().encodeToString(x963(pair.public as ECPublicKey))))
            .toByteArray()

        fun channel(secret: ByteArray, other: ByteArray, isMac: Boolean = false): SealedChannel {
            val hello = try {
                Json.decodeFromString(Hello.serializer(), other.decodeToString())
            } catch (e: IllegalArgumentException) { throw LinkException("bad hello", e) }
            if (secret.size != 32 || hello.version != VERSION) throw LinkException("bad hello")
            val shared = try {
                KeyAgreement.getInstance("ECDH").run {
                    init(pair.private)
                    doPhase(publicKey(Base64.getDecoder().decode(hello.key)), true)
                    generateSecret()
                }
            } catch (e: Exception) { throw LinkException("bad key", e) }
            val phoneFrame = if (isMac) other else frame
            val macFrame = if (isMac) frame else other
            val info = "keystone-phone-1".toByteArray() + sha256(phoneFrame) + sha256(macFrame)
            val keys = hkdf(shared, secret, info, 64)
            val fromPhone = keys.copyOfRange(0, 32)
            val fromMac = keys.copyOfRange(32, 64)
            return if (isMac) SealedChannel(fromMac, fromPhone) else SealedChannel(fromPhone, fromMac)
        }
    }

    fun newSecret() = ByteArray(32).also { SecureRandom().nextBytes(it) }

    private fun sha256(data: ByteArray) = MessageDigest.getInstance("SHA-256").digest(data)

    private fun hkdf(key: ByteArray, salt: ByteArray, info: ByteArray, length: Int): ByteArray {
        fun hmac(key: ByteArray, data: ByteArray) = Mac.getInstance("HmacSHA256").run { init(SecretKeySpec(key, "HmacSHA256")); doFinal(data) }
        val extracted = hmac(salt, key)
        var result = ByteArray(0)
        var block = ByteArray(0)
        var count = 1
        while (result.size < length) {
            block = hmac(extracted, block + info + byteArrayOf(count++.toByte()))
            result += block
        }
        return result.copyOf(length)
    }

    /** 4, then x and y, 32 bytes each. */
    private fun x963(key: ECPublicKey): ByteArray {
        fun bytes(value: BigInteger) = value.toByteArray().let { if (it.size > 32) it.copyOfRange(it.size - 32, it.size) else ByteArray(32 - it.size) + it }
        return byteArrayOf(4) + bytes(key.w.affineX) + bytes(key.w.affineY)
    }

    private fun publicKey(bytes: ByteArray): java.security.PublicKey {
        require(bytes.size == 65 && bytes[0] == 4.toByte())
        val curve = AlgorithmParameters.getInstance("EC").apply { init(ECGenParameterSpec("secp256r1")) }.getParameterSpec(ECParameterSpec::class.java)
        val x = BigInteger(1, bytes.copyOfRange(1, 33))
        val y = BigInteger(1, bytes.copyOfRange(33, 65))
        // A point off the curve could give our key away bit by bit; not every provider checks.
        val p = (curve.curve.field as java.security.spec.ECFieldFp).p
        require(x < p && y < p && (y * y).mod(p) == (x.modPow(BigInteger.valueOf(3), p) + curve.curve.a * x + curve.curve.b).mod(p))
        return KeyFactory.getInstance("EC").generatePublic(ECPublicKeySpec(ECPoint(x, y), curve))
    }
}

/** Seals and opens messages in order: one repeated, dropped, changed or out of turn doesn't open. */
class SealedChannel(sending: ByteArray, receiving: ByteArray) {
    private val sendKey = SecretKeySpec(sending, "AES")
    private val receiveKey = SecretKeySpec(receiving, "AES")
    private var sent = 0L
    private var received = 0L

    private fun cipher(mode: Int, key: SecretKeySpec, count: Long) = Cipher.getInstance("AES/GCM/NoPadding").apply {
        init(mode, key, GCMParameterSpec(128, ByteBuffer.allocate(12).putInt(0).putLong(count).array()))
    }

    fun seal(message: ByteArray): ByteArray = cipher(Cipher.ENCRYPT_MODE, sendKey, sent).doFinal(message).also { sent++ }

    fun open(frame: ByteArray): ByteArray = try {
        cipher(Cipher.DECRYPT_MODE, receiveKey, received).doFinal(frame).also { received++ }
    } catch (e: java.security.GeneralSecurityException) { throw LinkException("doesn't open", e) }
}

/** What the Mac shows as a QR code: where to find it on the Wi-Fi and a secret for this one time. */
class PairingCode private constructor(val service: String, val secret: ByteArray) {
    companion object {
        fun from(text: String): PairingCode? {
            val parts = text.trim().split(":")
            if (parts.size != 3 || parts[0] != "keystone1" || parts[1].isEmpty()) return null
            val secret = try { Base64.getUrlDecoder().decode(parts[2]) } catch (_: IllegalArgumentException) { return null }
            return if (secret.size == 32) PairingCode(parts[1], secret) else null
        }
    }
}

/** One connection to the Mac over an open socket. Blocks: call it off the main thread. */
class Connection(private val socket: Socket) : AutoCloseable {
    private val input = DataInputStream(socket.getInputStream().buffered())
    private val output = socket.getOutputStream()
    private lateinit var channel: SealedChannel

    /** Says hello as a paired phone, or to pair (null). */
    fun open(phone: String?, secret: ByteArray) {
        socket.soTimeout = 15_000
        val opening = Link.Opening(phone)
        sendFrame(opening.frame)
        channel = opening.channel(secret, receiveFrame(Link.MAX_HELLO))
        socket.soTimeout = 120_000
    }

    fun ask(request: Request): Reply {
        sendFrame(channel.seal(Json.encodeToString(Request.serializer(), request).toByteArray()))
        val message = channel.open(receiveFrame(Link.MAX_FRAME)).decodeToString()
        return try { Json.decodeFromString(Reply.serializer(), message) } catch (e: IllegalArgumentException) { throw LinkException("bad reply", e) }
    }

    private fun sendFrame(data: ByteArray) {
        if (data.size > Link.MAX_FRAME) throw LinkException("too large")
        output.write(ByteBuffer.allocate(4).putInt(data.size).array())
        output.write(data)
        output.flush()
    }

    private fun receiveFrame(limit: Int): ByteArray {
        val length = input.readInt()
        if (length !in 1..limit) throw LinkException("bad frame")
        return ByteArray(length).also { input.readFully(it) }
    }

    override fun close() = socket.close()
}
