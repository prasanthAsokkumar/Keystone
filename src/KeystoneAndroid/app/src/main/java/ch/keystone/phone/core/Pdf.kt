package ch.keystone.phone.core

import java.io.ByteArrayOutputStream

/** A PDF of photographed pages. Android's own PdfDocument would unpack the JPEGs and make the file ten times as large. */
object Pdf {
    class Page(val jpeg: ByteArray, val width: Int, val height: Int)

    fun of(pages: List<Page>): ByteArray {
        val out = ByteArrayOutputStream()
        val starts = mutableListOf<Int>()
        fun text(s: String) = out.write(s.toByteArray(Charsets.ISO_8859_1))
        fun item(content: () -> Unit) { starts += out.size(); text("${starts.size} 0 obj\n"); content(); text("\nendobj\n") }
        text("%PDF-1.4\n")
        item { text("<</Type/Catalog/Pages 2 0 R>>") }
        // Each page takes three items: the page, what it draws, the picture.
        item { text("<</Type/Pages/Count ${pages.size}/Kids[${pages.indices.joinToString(" ") { "${3 + it * 3} 0 R" }}]>>") }
        pages.forEachIndexed { i, page ->
            val first = 3 + i * 3
            val height = 595 * page.height / page.width
            item { text("<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 $height]/Contents ${first + 1} 0 R/Resources<</XObject<</P ${first + 2} 0 R>>>>>>") }
            val draw = "q 595 0 0 $height 0 0 cm /P Do Q"
            item { text("<</Length ${draw.length}>>stream\n$draw\nendstream") }
            item {
                text("<</Type/XObject/Subtype/Image/Width ${page.width}/Height ${page.height}/ColorSpace/DeviceRGB/BitsPerComponent 8/Filter/DCTDecode/Length ${page.jpeg.size}>>stream\n")
                out.write(page.jpeg)
                text("\nendstream")
            }
        }
        val table = out.size()
        text("xref\n0 ${starts.size + 1}\n0000000000 65535 f \n")
        starts.forEach { text("%010d 00000 n \n".format(it)) }
        text("trailer<</Size ${starts.size + 1}/Root 1 0 R>>\nstartxref\n$table\n%%EOF\n")
        return out.toByteArray()
    }
}
