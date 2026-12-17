package ch.keystone.phone.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Devices
import androidx.compose.material.icons.outlined.QrCodeScanner
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import ch.keystone.phone.PhoneStore
import ch.keystone.phone.R
import kotlinx.coroutines.launch

/** Before pairing: what to do on the Mac, and the camera for its code. */
@Composable
fun PairPage(store: PhoneStore) {
    val clipboard = LocalClipboard.current
    val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).safeDrawingPadding().padding(24.dp, 48.dp), Arrangement.spacedBy(24.dp), Alignment.CenterHorizontally) {
        Icon(Icons.Outlined.Devices, null, Modifier.size(80.dp), MaterialTheme.colorScheme.primary)
        Text(stringResource(R.string.connect_title), style = MaterialTheme.typography.headlineMedium, textAlign = TextAlign.Center)
        Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(16.dp)) {
            listOf(R.string.step1, R.string.step2, R.string.step3).forEachIndexed { i, step ->
                Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    Badge(Modifier.size(24.dp), MaterialTheme.colorScheme.primary, MaterialTheme.colorScheme.onPrimary) { Text("${i + 1}") }
                    Text(stringResource(step))
                }
            }
        }
        store.trouble?.let { TroubleText(it) }
        if (store.isSyncing) {
            CircularProgressIndicator()
            Text(stringResource(R.string.connecting))
        } else Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
            Button({ store.screen = PhoneStore.Screen.ScanCode }, Modifier.fillMaxWidth().height(52.dp)) {
                Icon(Icons.Outlined.QrCodeScanner, null)
                Spacer(Modifier.width(8.dp))
                Text(stringResource(R.string.scan_code))
            }
            TextButton({
                scope.launch { store.pair(clipboard.getClipEntry()?.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.text?.toString().orEmpty()) }
            }, Modifier.align(Alignment.CenterHorizontally)) { Text(stringResource(R.string.paste)) }
        }
        Text(stringResource(R.string.no_cloud), color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall, textAlign = TextAlign.Center)
    }
}
