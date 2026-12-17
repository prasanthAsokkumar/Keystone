package ch.keystone.phone.ui

import android.text.format.DateFormat
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import ch.keystone.phone.PhoneStore
import ch.keystone.phone.R
import ch.keystone.phone.core.Change
import ch.keystone.phone.core.Snapshot
import ch.keystone.phone.core.isPossible
import ch.keystone.phone.core.upcoming
import java.time.Duration
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.YearMonth
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.ChronoUnit

/** Every appointment to come, by month; a tap changes one (S-076). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppointmentsPage(store: PhoneStore) {
    val data = store.data
    val all = data.upcoming()
    val zone = ZoneId.systemDefault()
    val locale = LocalConfiguration.current.locales[0]
    PullToRefreshBox(false, store::sync) {
        if (all.isEmpty()) Empty(Icons.Outlined.CalendarMonth, stringResource(R.string.no_appointments),
            stringResource(if (data.takesAppointments) R.string.no_appointments_text else R.string.old_mac)) {
            if (data.takesAppointments) Button({ store.edit(null) }) { Text(stringResource(R.string.add_appointment)) }
        } else LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            // One that has already begun belongs to this month.
            all.groupBy { maxOf(YearMonth.from(it.starts(zone)), YearMonth.now()) }.forEach { (month, meetings) ->
                item { SectionTitle(month.format(DateTimeFormatter.ofPattern("LLLL yyyy", locale))) }
                item {
                    Group {
                        meetings.forEachIndexed { i, meeting ->
                            if (i > 0) HorizontalDivider(Modifier.padding(start = 72.dp))
                            AppointmentRow(meeting, data.isAdmin, if (data.takesAppointments) ({ store.edit(meeting) }) else null)
                        }
                    }
                }
            }
            if (!data.takesAppointments) item { Note(stringResource(R.string.old_mac)) }
        }
    }
}

@Composable
private fun AppointmentRow(meeting: Snapshot.Meeting, showsOwner: Boolean, open: (() -> Unit)?) {
    val zone = ZoneId.systemDefault()
    val start = meeting.starts(zone)
    val end = meeting.ends(zone)
    val oneDay = start.toLocalDate() == end.toLocalDate()
    val time = when {
        meeting.isAllDay && oneDay -> stringResource(R.string.all_day)
        meeting.isAllDay -> stringResource(R.string.all_day_until, end.toLocalDate().text())
        oneDay -> "${meeting.start.time()}–${meeting.end.time()}"
        else -> "${meeting.start.time()} – ${end.toLocalDate().text()}, ${meeting.end.time()}"
    }
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    Row((if (open != null) Modifier.clickable(onClick = open) else Modifier.semantics(mergeDescendants = true) {}).fillMaxWidth().heightIn(min = 64.dp).padding(end = 16.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.width(72.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text("${start.dayOfMonth}", style = MaterialTheme.typography.titleLarge)
            Text(start.format(DateTimeFormatter.ofPattern("EEE", LocalConfiguration.current.locales[0])), color = muted, style = MaterialTheme.typography.bodySmall)
        }
        Column(Modifier.weight(1f).padding(vertical = 8.dp)) {
            Text(meeting.title)
            Text(listOfNotNull(time, (meeting.owner ?: stringResource(R.string.shared)).takeIf { showsOwner }).joinToString(" · "), color = muted, style = MaterialTheme.typography.bodyMedium)
            if (meeting.place.isNotEmpty()) Text(meeting.place, color = muted, style = MaterialTheme.typography.bodyMedium)
        }
    }
}

/** Minutes before, as on the Mac; null for no reminder. */
private val reminders = listOf(null to R.string.remind_none, 0 to R.string.remind_start, 15 to R.string.remind_15, 60 to R.string.remind_60,
    1440 to R.string.remind_1440, 2880 to R.string.remind_2880)

/** Add Appointment / Edit Appointment. */
@Composable
fun AppointmentPage(store: PhoneStore, close: () -> Unit) {
    val data = store.data
    val editing = store.meeting
    val zone = ZoneId.systemDefault()
    // Kept as text: the lock and a turned phone must not lose what was typed.
    val first = editing?.starts(zone)?.toLocalDateTime() ?: LocalDateTime.now().truncatedTo(ChronoUnit.HOURS).plusHours(1)
    var title by rememberSaveable { mutableStateOf(editing?.title.orEmpty()) }
    var place by rememberSaveable { mutableStateOf(editing?.place.orEmpty()) }
    var notes by rememberSaveable { mutableStateOf(editing?.notes.orEmpty()) }
    var isAllDay by rememberSaveable { mutableStateOf(editing?.isAllDay ?: false) }
    var start by rememberSaveable { mutableStateOf(first) }
    var end by rememberSaveable { mutableStateOf(editing?.ends(zone)?.toLocalDateTime() ?: first.plusHours(1)) }
    var person by rememberSaveable { mutableStateOf(editing?.person) }
    var remind by rememberSaveable { mutableStateOf(if (editing == null) 60 else editing.remind) }
    var deleting by remember { mutableStateOf(false) }
    // Moving the start moves the end along.
    val move = { to: LocalDateTime -> end = end.plus(Duration.between(start, to)); start = to }

    val change = Change(if (editing == null) Change.Kind.appointment else Change.Kind.appointmentChanged, target = editing?.id, title = title.trim(), person = person,
        place = place.trim(), notes = notes, remind = remind, isAllDay = isAllDay,
        day = start.toLocalDate().takeIf { isAllDay }, lastDay = end.toLocalDate().takeIf { isAllDay },
        start = start.atZone(zone).toInstant().takeIf { !isAllDay }, end = end.atZone(zone).toInstant().takeIf { !isAllDay })
    Form(stringResource(if (editing == null) R.string.add_appointment else R.string.edit_appointment), close, title.isNotBlank() && change.isPossible(),
        { store.add(change); close() }, if (editing == null) R.string.add else R.string.save, startsTyping = editing == null) { focus ->
        val sentences = KeyboardOptions(KeyboardCapitalization.Sentences)
        OutlinedTextField(title, { title = it }, Modifier.fillMaxWidth().focusRequester(focus), label = { Text(stringResource(R.string.appointment_title)) }, keyboardOptions = sentences)
        OutlinedTextField(place, { place = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.where)) }, keyboardOptions = sentences)
        Row(Modifier.toggleable(isAllDay, role = Role.Switch) {
            isAllDay = it
            // From a whole day to a time: the next full hour, for an hour.
            if (!it && end <= start) { start = start.toLocalDate().atTime(minOf(LocalTime.now().hour + 1, 22), 0); end = start.plusHours(1) }
        }, verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.all_day), Modifier.weight(1f))
            Switch(isAllDay, null)
        }
        Moment(R.string.starts, start, isAllDay, move)
        Moment(R.string.ends, end, isAllDay) { end = it }
        if (!change.isPossible()) Text(stringResource(R.string.ends_before), color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodyMedium)
        if (data.isAdmin) PersonChoice(data.people, person) { person = it }
        Choice(R.string.remind, reminders.map { it.first }, remind, { minutes -> stringResource(reminders.firstOrNull { it.first == minutes }?.second ?: R.string.remind_60) }) { remind = it }
        OutlinedTextField(notes, { notes = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.notes)) }, minLines = 2, keyboardOptions = sentences)
        if (editing != null) OutlinedButton({ deleting = true }, Modifier.fillMaxWidth(), colors = ButtonDefaults.outlinedButtonColors(contentColor = MaterialTheme.colorScheme.error)) {
            Text(stringResource(R.string.delete_appointment))
        }
    }
    // Asks first: the phone has no Undo.
    if (deleting && editing != null) AlertDialog({ deleting = false }, {
        TextButton({ deleting = false; store.add(Change(Change.Kind.appointmentDeleted, target = editing.id)); close() }) {
            Text(stringResource(R.string.delete), color = MaterialTheme.colorScheme.error)
        }
    }, dismissButton = { TextButton({ deleting = false }) { Text(stringResource(R.string.cancel)) } },
        title = { Text(stringResource(R.string.delete_question, editing.title)) }, text = { Text(stringResource(R.string.delete_appointment_note)) })
}

/** A day, and its time unless it's all day. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Moment(label: Int, moment: LocalDateTime, isAllDay: Boolean, choose: (LocalDateTime) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        DayField(label, moment.toLocalDate(), modifier = Modifier.weight(1.4f)) { choose(LocalDateTime.of(it ?: LocalDate.now(), moment.toLocalTime())) }
        if (!isAllDay) OutlinedTextField(
            moment.format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(LocalConfiguration.current.locales[0])), {}, Modifier.weight(1f), readOnly = true, singleLine = true,
            label = { Text(stringResource(R.string.time)) },
            trailingIcon = { IconButton({ open = true }) { Icon(Icons.Outlined.Schedule, stringResource(label) + ", " + stringResource(R.string.time)) } })
    }
    if (!open) return
    val state = rememberTimePickerState(moment.hour, moment.minute, DateFormat.is24HourFormat(LocalContext.current))
    AlertDialog({ open = false }, { TextButton({ open = false; choose(moment.toLocalDate().atTime(state.hour, state.minute)) }) { Text(stringResource(R.string.ok)) } },
        dismissButton = { TextButton({ open = false }) { Text(stringResource(R.string.cancel)) } }, text = { TimeInput(state) })
}
