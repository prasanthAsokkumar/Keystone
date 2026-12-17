package ch.keystone.phone.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Draw
import androidx.compose.material.icons.outlined.RadioButtonUnchecked
import androidx.compose.material.icons.outlined.Umbrella
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import ch.keystone.phone.PhoneStore
import ch.keystone.phone.PhoneStore.Trouble
import ch.keystone.phone.R
import ch.keystone.phone.core.*
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** What to deal with, soonest first; a tap on the circle ticks a task or bill. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TodayPage(store: PhoneStore) {
    // Worked out from the phone's own day, so it's right without the Mac.
    val today = LocalDate.now()
    val data = store.data
    val due = data.due(today)
    val shown = due.map { it.id }.toSet()
    val open = data.tasks.filter { it.id !in shown }
    var paying by remember { mutableStateOf<Due?>(null) }
    val tick = { line: Due ->
        val kind = if (line.kind == Due.Kind.Task) Change.Kind.taskDone else Change.Kind.billPaid
        store.add(Change(kind, today, line.id, data.documents.firstOrNull { it.id == line.id }?.due))
    }
    // A task can be ticked again on the Mac; a bill wrongly marked paid isn't paid.
    val ask = { line: Due -> if (line.kind == Due.Kind.Task) tick(line) else paying = line }
    val edit = { line: Due ->
        if (line.kind is Due.Kind.Appointment && data.takesAppointments) ({ store.edit(data.appointments.first { it.id == line.id }) }) else null
    }

    Column {
        PullToRefreshBox(false, store::sync, Modifier.weight(1f)) {
            // Away from the Mac is normal: the bottom line says it, Settings explains it.
            val trouble = store.trouble.takeIf { it != Trouble.NotFound }
            if (due.isEmpty() && open.isEmpty() && trouble == null) Empty(Icons.Outlined.CheckCircle, stringResource(R.string.all_clear), stringResource(R.string.nothing_due))
            else LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (trouble != null) item { TroubleText(trouble) }
                fun section(title: Int, lines: List<Due>) {
                    if (lines.isEmpty()) return
                    item { SectionTitle(stringResource(title)) }
                    item { Group { lines.forEachIndexed { i, line -> if (i > 0) Line(); DueRow(line, today, data.isAdmin, onOpen = edit(line), onTick = { ask(line) }) } } }
                }
                section(R.string.overdue, due.filter { it.day < today })
                section(R.string.today, due.filter { it.day == today })
                section(R.string.coming_up, due.filter { it.day > today })
                if (open.isNotEmpty()) {
                    item { SectionTitle(stringResource(R.string.other_tasks)) }
                    item {
                        Group {
                            open.forEachIndexed { i, task ->
                                val line = Due(task.id, Due.Kind.Task, task.title, task.owner, task.due ?: today)
                                if (i > 0) Line()
                                DueRow(line, today, data.isAdmin, showsDay = task.due != null) { ask(line) }
                            }
                        }
                    }
                }
                if (due.any { it.kind == Due.Kind.CancelPolicy || it.kind == Due.Kind.CancelContract }) item { Note(stringResource(R.string.guide)) }
            }
        }
        SyncLine(store)
    }
    paying?.let { line ->
        AlertDialog({ paying = null }, { TextButton({ paying = null; tick(line) }) { Text(stringResource(R.string.mark_paid)) } },
            dismissButton = { TextButton({ paying = null }) { Text(stringResource(R.string.cancel)) } },
            title = { Text(stringResource(R.string.mark_paid_question, line.title)) }, text = { Text(stringResource(R.string.never_pays)) })
    }
}

@Composable
private fun DueRow(line: Due, today: LocalDate, showsOwner: Boolean, showsDay: Boolean = true, onOpen: (() -> Unit)? = null, onTick: () -> Unit) {
    val kind = line.kind
    val day = line.day.text()
    val what = when (kind) {
        is Due.Kind.Bill, Due.Kind.Task -> when {
            !showsDay -> null
            line.day == today -> stringResource(R.string.due_today)
            else -> stringResource(R.string.due_on, day)
        }
        is Due.Kind.Appointment -> if (kind.isAllDay) day else "$day, ${kind.start.time()}"
        Due.Kind.CancelPolicy, Due.Kind.CancelContract -> stringResource(R.string.cancel_by_day, day)
        is Due.Kind.Date -> day
    }
    val detail = listOfNotNull(what, line.owner.takeIf { showsOwner }).joinToString(" · ")
    Row((if (onOpen != null) Modifier.clickable(onClick = onOpen) else Modifier).fillMaxWidth().heightIn(min = 64.dp).padding(end = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.width(56.dp), Alignment.Center) {
            when (kind) {
                is Due.Kind.Bill, Due.Kind.Task -> IconButton(onTick) {
                    Icon(Icons.Outlined.RadioButtonUnchecked, stringResource(if (kind == Due.Kind.Task) R.string.mark_done else R.string.mark_paid), tint = MaterialTheme.colorScheme.primary)
                }
                is Due.Kind.Appointment -> Icon(Icons.Outlined.CalendarMonth, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                Due.Kind.CancelPolicy -> Icon(Icons.Outlined.Umbrella, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                Due.Kind.CancelContract -> Icon(Icons.Outlined.Draw, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                is Due.Kind.Date -> Icon(dateIcon(kind.kind), null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        Column(Modifier.weight(1f).padding(vertical = 8.dp)) {
            Text(line.title)
            if (detail.isNotEmpty()) Text(detail, style = MaterialTheme.typography.bodyMedium,
                color = if (line.day < today) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (kind is Due.Kind.Bill) Text(Money.exact(kind.amount), Modifier.padding(start = 8.dp))
    }
}

/** "Synced 14:32 · 2 to send", at the bottom of Today. */
@Composable
private fun SyncLine(store: PhoneStore) {
    val at = store.syncedAt?.let { if (it.atZone(ZoneId.systemDefault()).toLocalDate() == LocalDate.now()) it.time() else it.dayAndTime() }
    val text = if (store.isSyncing) stringResource(R.string.syncing) else listOfNotNull(
        if (store.trouble == Trouble.NotFound) stringResource(R.string.not_in_reach) else null,
        at?.let { stringResource(R.string.synced, it) },
        store.waiting.size.takeIf { it > 0 }?.let { stringResource(R.string.to_send, it) },
    ).joinToString(" · ")
    Row(Modifier.fillMaxWidth().padding(20.dp, 8.dp, 88.dp, 12.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        if (store.isSyncing) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
        Text(text, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
    }
}

@Composable
private fun Instant.format(formatter: DateTimeFormatter): String =
    atZone(ZoneId.systemDefault()).format(formatter.withLocale(LocalConfiguration.current.locales[0]))

@Composable
fun Instant.time() = format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT))

@Composable
fun Instant.dayAndTime() = format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT))
