package ch.keystone.phone.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.WarningAmber
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import ch.keystone.phone.PhoneStore.Trouble
import ch.keystone.phone.R
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** "4 Dec 2026", kept on one line. */
@Composable
fun LocalDate.text(): String =
    format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(LocalConfiguration.current.locales[0])).replace(' ', ' ')

/** A page above the others: back or cancel on the left, one action on the right. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FullPage(title: String, close: () -> Unit, closes: Boolean = false, action: @Composable () -> Unit = {}, content: @Composable (Modifier) -> Unit) {
    Scaffold(topBar = {
        TopAppBar(title = { Text(title, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis) }, navigationIcon = {
            IconButton(close) {
                if (closes) Icon(Icons.Filled.Close, stringResource(R.string.cancel)) else Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.back))
            }
        }, actions = { action() })
    }) { content(Modifier.padding(it).imePadding().fillMaxSize()) }
}

@Composable
fun SectionTitle(text: String) =
    Text(text, Modifier.padding(start = 4.dp, top = 8.dp).semantics { heading() }, MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.titleSmall)

@Composable
fun Group(content: @Composable ColumnScope.() -> Unit) =
    Card(Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(MaterialTheme.colorScheme.surfaceContainerLow)) { Column(content = content) }

@Composable
fun Line() = HorizontalDivider(Modifier.padding(start = 56.dp))

@Composable
fun Note(text: String, modifier: Modifier = Modifier) =
    Text(text, modifier.padding(horizontal = 4.dp), MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)

/** Name and value; the value can be copied. */
@Composable
fun Field(name: String, value: String, important: Boolean = false, stacked: Boolean = false) {
    val color = if (important) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant
    if (stacked) Column(Modifier.fillMaxWidth().padding(16.dp, 12.dp)) {
        Text(name)
        SelectionContainer { Text(value, color = color) }
    } else Row(Modifier.fillMaxWidth().padding(16.dp, 12.dp), Arrangement.spacedBy(16.dp)) {
        Text(name)
        SelectionContainer(Modifier.weight(1f)) { Text(value, Modifier.fillMaxWidth(), color, textAlign = TextAlign.End) }
    }
}

@Composable
fun Empty(icon: ImageVector, title: String, text: String, action: @Composable () -> Unit = {}) =
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(32.dp), Arrangement.spacedBy(12.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
        Icon(icon, null, Modifier.size(48.dp), MaterialTheme.colorScheme.onSurfaceVariant)
        Text(title, style = MaterialTheme.typography.titleLarge, textAlign = TextAlign.Center)
        Text(text, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
        action()
    }

@Composable
fun TroubleText(trouble: Trouble) {
    val color: Color = MaterialTheme.colorScheme.tertiary
    Row(Modifier.padding(4.dp), Arrangement.spacedBy(12.dp)) {
        Icon(Icons.Outlined.WarningAmber, null, tint = color)
        Text(stringResource(when (trouble) {
            Trouble.NotFound -> R.string.trouble_not_found
            Trouble.BadCode -> R.string.trouble_code
            Trouble.Refused -> R.string.trouble_refused
            Trouble.Removed -> R.string.trouble_removed
            Trouble.NotKept -> R.string.trouble_not_kept
        }), color = color, style = MaterialTheme.typography.bodyMedium)
    }
}
