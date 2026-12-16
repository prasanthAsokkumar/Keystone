package ch.keystone.phone.ui

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Matrix
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Size
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.ImageProxy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.view.LifecycleCameraController
import androidx.camera.view.PreviewView
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DocumentScanner
import androidx.compose.material.icons.outlined.NoPhotography
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewModelScope
import ch.keystone.phone.PhoneStore
import ch.keystone.phone.R
import ch.keystone.phone.core.Change
import ch.keystone.phone.core.PairingCode
import ch.keystone.phone.core.Pdf
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.util.concurrent.Executors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Asks for the camera once; null until answered, false without one. */
@Composable
private fun cameraAllowed(): Boolean? {
    val context = LocalContext.current
    val exists = context.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)
    var allowed by remember {
        mutableStateOf(if (!exists) false else if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) true else null)
    }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed = it }
    LaunchedEffect(Unit) { if (allowed == null) ask.launch(Manifest.permission.CAMERA) }
    return allowed
}

@Composable
private fun rememberCamera(use: Int, set: LifecycleCameraController.() -> Unit): LifecycleCameraController {
    val context = LocalContext.current
    val owner = LocalLifecycleOwner.current
    val camera = remember {
        LifecycleCameraController(context).apply { cameraSelector = CameraSelector.DEFAULT_BACK_CAMERA; setEnabledUseCases(use); set() }
    }
    DisposableEffect(owner) { camera.bindToLifecycle(owner); onDispose { camera.unbind() } }
    return camera
}

/** The camera, looking for Keystone's QR code only. Read on the phone, by a library inside the app. */
@Composable
fun CodePage(close: () -> Unit, found: (String) -> Unit) = FullPage(stringResource(R.string.scan_code), close) { modifier ->
    when (cameraAllowed()) {
        null -> Box(modifier)
        false -> Box(modifier) { Empty(Icons.Outlined.NoPhotography, stringResource(R.string.no_camera), stringResource(R.string.no_camera_code)) }
        true -> {
            val context = LocalContext.current
            val work = remember { Executors.newSingleThreadExecutor() }
            DisposableEffect(Unit) { onDispose { work.shutdown() } }
            val tell by rememberUpdatedState(found)
            val camera = rememberCamera(LifecycleCameraController.IMAGE_ANALYSIS) {
                var isDone = false
                imageAnalysisResolutionSelector = ResolutionSelector.Builder().setResolutionStrategy(
                    ResolutionStrategy(Size(1280, 960), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER)).build()
                setImageAnalysisAnalyzer(work) { image ->
                    val text = image.use(::readCode)
                    if (text != null && PairingCode.from(text) != null) ContextCompat.getMainExecutor(context).execute { if (!isDone) { isDone = true; tell(text) } }
                }
            }
            AndroidView({ PreviewView(it).apply { controller = camera } }, modifier)
        }
    }
}

private fun readCode(image: ImageProxy): String? {
    val plane = image.planes[0]
    return readCode(ByteArray(plane.buffer.remaining()).also { plane.buffer.get(it) }, plane.rowStride, image.width, image.height)
}

/** The text of a QR code in a camera picture's brightness values. */
internal fun readCode(bytes: ByteArray, stride: Int, width: Int, height: Int): String? {
    // The last line may be cut off after the picture's width.
    val full = if (bytes.size < stride * height) bytes.copyOf(stride * height) else bytes
    val source = PlanarYUVLuminanceSource(full, stride, height, 0, 0, width, height, false)
    return try {
        QRCodeReader().decode(BinaryBitmap(HybridBinarizer(source)), mapOf(DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE), DecodeHintType.TRY_HARDER to true)).text
    } catch (_: ReaderException) { null }
}

/** base64 and the phone's memory set the limit, below the Mac's own. */
private const val MAX_FILE = 30 * 1024 * 1024

/** A letter for the Mac's Inbox: each page photographed, or a file. */
@Composable
fun ScanPage(store: PhoneStore, close: () -> Unit) {
    val context = LocalContext.current
    // The store's, not the page's: the lock takes the page away while a file is chosen.
    val scope = store.viewModelScope
    val choose = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) scope.launch {
            val (name, data) = withContext(Dispatchers.IO) { readFile(context, uri) } ?: return@launch
            val type = name.substringAfterLast('.', "").lowercase()
            when {
                type !in listOf("pdf", "jpg", "jpeg", "png", "heic") -> store.scanProblem = R.string.file_kind
                data.size > MAX_FILE -> store.scanProblem = R.string.file_too_large
                else -> { store.add(Change(Change.Kind.scan, fileName = name, file = data)); close() }
            }
        }
    }
    val chooseFile = { choose.launch(arrayOf("application/pdf", "image/*")) }
    val pages = store.pages
    var isBusy by remember { mutableStateOf(false) }
    FullPage(stringResource(R.string.scan_letter), close, closes = true, action = { if (pages.isEmpty()) TextButton(chooseFile) { Text(stringResource(R.string.choose_file)) } }) { modifier ->
        when (cameraAllowed()) {
            null -> Box(modifier)
            false -> Box(modifier) { Empty(Icons.Outlined.DocumentScanner, stringResource(R.string.no_camera), stringResource(R.string.no_camera_scan)) { Button(chooseFile) { Text(stringResource(R.string.choose_file)) } } }
            true -> Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
                val camera = rememberCamera(LifecycleCameraController.IMAGE_CAPTURE) { imageCaptureMode = ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY }
                AndroidView({ PreviewView(it).apply { controller = camera; scaleType = PreviewView.ScaleType.FIT_CENTER } }, Modifier.fillMaxWidth().weight(1f))
                Column(Modifier.padding(16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                    Text(if (pages.isEmpty()) stringResource(R.string.fill_frame) else stringResource(R.string.pages, pages.size), color = MaterialTheme.colorScheme.onSurfaceVariant)
                    val take = {
                        isBusy = true
                        camera.takePicture(ContextCompat.getMainExecutor(context), object : ImageCapture.OnImageCapturedCallback() {
                            override fun onCaptureSuccess(image: ImageProxy) {
                                scope.launch { val page = withContext(Dispatchers.Default) { image.use(::page) }; store.pages += page; isBusy = false }
                            }
                            override fun onError(error: ImageCaptureException) { isBusy = false }
                        })
                    }
                    if (pages.isEmpty()) Button(take, enabled = !isBusy) { Text(stringResource(R.string.take_page)) }
                    else {
                        OutlinedButton(take, enabled = !isBusy) { Text(stringResource(R.string.take_page)) }
                        Button({
                            val pdf = Pdf.of(pages)
                            if (pdf.size > MAX_FILE) store.scanProblem = R.string.file_too_large else { store.add(Change(Change.Kind.scan, fileName = "Scan.pdf", file = pdf)); close() }
                        }, enabled = !isBusy) { Text(stringResource(R.string.send)) }
                        TextButton({ store.pages = pages.dropLast(1) }, enabled = !isBusy) { Text(stringResource(R.string.remove_last)) }
                    }
                }
            }
        }
    }
    store.scanProblem?.let { AlertDialog({ store.scanProblem = null }, { TextButton({ store.scanProblem = null }) { Text(stringResource(R.string.ok)) } }, text = { Text(stringResource(it)) }) }
}

/** Upright, at a size that stays readable for text recognition. */
private fun page(image: ImageProxy): Pdf.Page {
    val photo = image.toBitmap()
    val scale = minOf(1f, 2400f / maxOf(photo.width, photo.height))
    val turned = Bitmap.createBitmap(photo, 0, 0, photo.width, photo.height, Matrix().apply { postScale(scale, scale); postRotate(image.imageInfo.rotationDegrees.toFloat()) }, true)
    val jpeg = ByteArrayOutputStream().also { turned.compress(Bitmap.CompressFormat.JPEG, 75, it) }.toByteArray()
    return Pdf.Page(jpeg, turned.width, turned.height)
}

/** The file's name and content; one byte more than allowed is enough to know it's too large. */
private fun readFile(context: Context, uri: Uri): Pair<String, ByteArray>? = try {
    val name = context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
    val data = context.contentResolver.openInputStream(uri)?.use { it.readNBytesUpTo(MAX_FILE + 1) }
    if (name == null || data == null) null else name to data
} catch (_: IOException) { null } catch (_: SecurityException) { null }

private fun java.io.InputStream.readNBytesUpTo(limit: Int): ByteArray {
    val out = ByteArrayOutputStream()
    val part = ByteArray(64 * 1024)
    while (out.size() < limit) { val count = read(part, 0, minOf(part.size, limit - out.size())); if (count < 0) break; out.write(part, 0, count) }
    return out.toByteArray()
}
