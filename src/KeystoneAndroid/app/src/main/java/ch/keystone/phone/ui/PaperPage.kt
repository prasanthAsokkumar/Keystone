package ch.keystone.phone.ui

import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.graphics.pdf.PdfRenderer
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import ch.keystone.phone.PhoneStore
import ch.keystone.phone.R
import java.io.IOException
import java.nio.ByteBuffer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** A document's pages, one below the other; two fingers zoom. Shown here and not in another app, so it stays behind the lock. */
@Composable
fun PaperPage(store: PhoneStore, paper: PhoneStore.Paper) {
    val pages by produceState<Pages?>(null, paper) {
        val opened = withContext(Dispatchers.IO) { Pages.open(store, paper) }
        value = opened
        awaitDispose { opened.close() }
    }
    FullPage(paper.title, { store.paper = null }) { modifier ->
        val shown = pages
        when {
            shown == null -> Box(modifier, Alignment.Center) { CircularProgressIndicator() }
            shown.ratios.isEmpty() -> Box(modifier) { Empty(Icons.Outlined.Description, stringResource(R.string.cant_open), stringResource(R.string.cant_show)) }
            else -> BoxWithConstraints(modifier.background(MaterialTheme.colorScheme.surfaceContainer)) {
                var zoom by remember { mutableFloatStateOf(1f) }
                val width = maxWidth
                val pixels = with(LocalDensity.current) { width.roundToPx() }
                val fingers = rememberTransformableState { change, _, _ -> zoom = (zoom * change).coerceIn(1f, 4f) }
                // Only two fingers: one scrolls.
                Box(Modifier.fillMaxSize().transformable(fingers, canPan = { false }).horizontalScroll(rememberScrollState())) {
                    LazyColumn(Modifier.width(width * zoom).fillMaxHeight(), contentPadding = PaddingValues(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        items(shown.ratios.size) { index ->
                            val picture by produceState<Bitmap?>(null, shown, index) { value = shown.picture(index, pixels * 2) }
                            val description = stringResource(R.string.page_of, index + 1, shown.ratios.size)
                            Box(Modifier.fillMaxWidth().aspectRatio(shown.ratios[index]).background(Color.White)) {
                                picture?.let { Image(it.asImageBitmap(), description, Modifier.fillMaxSize(), contentScale = ContentScale.Fit) }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** A PDF's pages, or one picture. Empty when it can't be read. */
private class Pages(private val renderer: PdfRenderer?, private val image: Bitmap?) {
    private val one = Mutex()
    private var isClosed = false
    /** Width over height of each page. */
    val ratios: List<Float> = when {
        renderer != null -> List(renderer.pageCount) { i -> renderer.openPage(i).use { it.width.toFloat() / it.height } }
        image != null -> listOf(image.width.toFloat() / image.height)
        else -> emptyList()
    }

    suspend fun picture(index: Int, width: Int): Bitmap? = image ?: withContext(Dispatchers.Default) {
        // The renderer does one page at a time.
        one.withLock {
            if (isClosed || renderer == null) return@withLock null
            renderer.openPage(index).use { page ->
                val size = width.coerceAtMost(3000)
                Bitmap.createBitmap(size, (size * page.height / page.width).coerceIn(1, 6000), Bitmap.Config.ARGB_8888).also {
                    it.eraseColor(android.graphics.Color.WHITE)
                    page.render(it, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                }
            }
        }
    }

    fun close() {
        // Busy drawing: then the page in work finishes, and the memory goes with the garbage collector.
        if (one.tryLock()) try { isClosed = true; renderer?.close() } finally { one.unlock() }
    }

    companion object {
        fun open(store: PhoneStore, paper: PhoneStore.Paper): Pages = try {
            if (paper.fileName.endsWith(".pdf", ignoreCase = true)) Pages(PdfRenderer(store.file(paper)), null)
            else Pages(null, ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(paper.data))) { decoder, info, _ ->
                val side = maxOf(info.size.width, info.size.height)
                if (side > 3000) decoder.setTargetSize(info.size.width * 3000 / side, info.size.height * 3000 / side)
            })
        } catch (_: IOException) { Pages(null, null) } catch (_: SecurityException) { Pages(null, null) } // Broken, or with a password.
    }
}
