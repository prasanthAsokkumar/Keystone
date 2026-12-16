package ch.keystone.phone.ui

import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CodeTest {
    /** A code on its side, in a camera picture whose lines are padded and whose last one is cut off. */
    @Test
    fun theCameraPictureIsRead() {
        val text = "keystone1:Keystone-0a1b2c3d:" + "Ab9_-".repeat(8) + "xyz"
        val code = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 400, 400)
        val stride = 1344
        val picture = ByteArray(stride * 960 - 64) { 200.toByte() }
        for (y in 0 until 400) for (x in 0 until 400) if (code[x, y]) picture[(x + 280) * stride + 1000 - y] = 40
        assertEquals(text, readCode(picture, stride, 1280, 960))
        assertNull(readCode(ByteArray(stride * 960), stride, 1280, 960))
    }
}
