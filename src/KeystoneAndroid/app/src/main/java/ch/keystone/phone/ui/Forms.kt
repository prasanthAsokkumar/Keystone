package ch.keystone.phone.ui

import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import ch.keystone.phone.PhoneLock
import ch.keystone.phone.PhoneStore
import ch.keystone.phone.R
import ch.keystone.phone.core.Change
import ch.keystone.phone.core.Money
import ch.keystone.phone.core.Snapshot
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

private val builtIn = listOf("Rent", "Bills", "Health insurance", "Other insurance", "Groceries", "Transport", "Subscriptions", "Taxes", "Pillar 3a",
    "Pension fund buy-in", "Childcare", "Medical costs", "Donations", "Other")

/** Add Expense: the amount first, since that is what's on the receipt. */
@Composable
fun ExpensePage(store: PhoneStore, close: () -> Unit) {
    val data = store.data
    var amountText by rememberSaveable { mutableStateOf("") }
    var title by rememberSaveable { mutableStateOf("") }
    var category by rememberSaveable { mutableStateOf("Groceries") }
    var day by rememberSaveable { mutableLongStateOf(LocalDate.now().toEpochDay()) }
    var person by rememberSaveable { mutableStateOf<String?>(null) }
    val amount = Money.parse(amountText)?.takeIf { it.signum() > 0 }
    val shownCategory = categoryTitle(category)
    val save = {
        store.add(Change(Change.Kind.expense, LocalDate.ofEpochDay(day), title = title.trim().ifEmpty { shownCategory }, amount = amount, category = category, person = person))
        close()
    }
    Form(stringResource(R.string.add_expense), close, amount != null, save) { first ->
        OutlinedTextField(amountText, { amountText = it }, Modifier.fillMaxWidth().focusRequester(first), label = { Text(stringResource(R.string.amount)) },
            isError = amountText.isNotBlank() && amount == null, singleLine = true, textStyle = MaterialTheme.typography.headlineSmall,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
        OutlinedTextField(title, { title = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.what_for)) }, singleLine = true,
            keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences))
        Choice(R.string.category, data.categories.ifEmpty { builtIn }, category, { categoryTitle(it) }) { category = it }
        DayField(R.string.date, LocalDate.ofEpochDay(day), latest = LocalDate.now()) { day = it!!.toEpochDay() }
        if (data.isAdmin) PersonChoice(data.people, person) { person = it }
    }
}

@Composable
fun TaskPage(store: PhoneStore, close: () -> Unit) {
    val data = store.data
    var title by rememberSaveable { mutableStateOf("") }
    var day by rememberSaveable { mutableStateOf<Long?>(null) }
    var person by rememberSaveable { mutableStateOf<String?>(null) }
    val save = { store.add(Change(Change.Kind.task, day?.let(LocalDate::ofEpochDay), title = title.trim(), person = person)); close() }
    Form(stringResource(R.string.add_task), close, title.isNotBlank(), save) { first ->
        OutlinedTextField(title, { title = it }, Modifier.fillMaxWidth().focusRequester(first), label = { Text(stringResource(R.string.task_title)) },
            keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences))
        DayField(R.string.due_date, day?.let(LocalDate::ofEpochDay), canClear = true) { day = it?.toEpochDay() }
        if (data.isAdmin) PersonChoice(data.people, person) { person = it }
    }
}

@Composable
fun Form(title: String, close: () -> Unit, isReady: Boolean, save: () -> Unit, action: Int = R.string.add, startsTyping: Boolean = true,
         content: @Composable ColumnScope.(FocusRequester) -> Unit) {
    val first = remember { FocusRequester() }
    LaunchedEffect(Unit) { if (startsTyping) first.requestFocus() }
    FullPage(title, close, closes = true, action = { TextButton(save, enabled = isReady) { Text(stringResource(action)) } }) {
        Column(it.verticalScroll(rememberScrollState()).padding(16.dp), Arrangement.spacedBy(16.dp)) { content(first) }
    }
}

/** Whose it is; only an admin's phone asks. */
@Composable
fun PersonChoice(people: List<Snapshot.Person>, person: String?, choose: (String?) -> Unit) {
    val shared = stringResource(R.string.shared)
    Choice(R.string.person, listOf<String?>(null) + people.map { it.id }, person, { id -> people.firstOrNull { it.id == id }?.name ?: shared }, choose)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun <T> Choice(label: Int, all: List<T>, chosen: T, name: @Composable (T) -> String, choose: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    ExposedDropdownMenuBox(open, { open = it }) {
        OutlinedTextField(name(chosen), {}, Modifier.fillMaxWidth().menuAnchor(ExposedDropdownMenuAnchorType.PrimaryNotEditable), readOnly = true,
            label = { Text(stringResource(label)) }, trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(open) })
        ExposedDropdownMenu(open, { open = false }) {
            all.forEach { item -> DropdownMenuItem({ Text(name(item)) }, { open = false; choose(item) }) }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DayField(label: Int, day: LocalDate?, latest: LocalDate? = null, canClear: Boolean = false, modifier: Modifier = Modifier.fillMaxWidth(), choose: (LocalDate?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    OutlinedTextField(day?.text() ?: stringResource(R.string.no_date), {}, modifier, readOnly = true, label = { Text(stringResource(label)) }, trailingIcon = {
        Row {
            if (canClear && day != null) IconButton({ choose(null) }) { Icon(Icons.Filled.Close, stringResource(R.string.clear)) }
            IconButton({ open = true }) { Icon(Icons.Outlined.CalendarMonth, stringResource(label)) }
        }
    })
    if (!open) return
    // The picker counts in UTC days.
    val state = rememberDatePickerState((day ?: LocalDate.now()).atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli(), selectableDates = object : SelectableDates {
        override fun isSelectableDate(utcTimeMillis: Long) = latest == null || utcDay(utcTimeMillis) <= latest
    })
    DatePickerDialog({ open = false }, { TextButton({ open = false; state.selectedDateMillis?.let { choose(utcDay(it)) } }) { Text(stringResource(R.string.ok)) } },
        dismissButton = { TextButton({ open = false }) { Text(stringResource(R.string.cancel)) } }) { DatePicker(state) }
}

private fun utcDay(millis: Long): LocalDate = Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate()

@Composable
fun SettingsPage(store: PhoneStore, lock: PhoneLock, close: () -> Unit) {
    val data = store.data
    val activity = LocalActivity.current ?: return
    var isOn by remember { mutableStateOf(lock.isOn(activity)) }
    var disconnecting by remember { mutableStateOf(false) }
    FullPage(stringResource(R.string.settings), close) { modifier ->
        Column(modifier.verticalScroll(rememberScrollState()).padding(16.dp), Arrangement.spacedBy(8.dp)) {
            SectionTitle("Mac")
            Group {
                Field(stringResource(R.string.signed_in_as), data.person.ifEmpty { stringResource(R.string.mac_owner) })
                Field(stringResource(R.string.sees), stringResource(if (data.isAdmin) R.string.everything else R.string.own_things))
                store.syncedAt?.let { Field(stringResource(R.string.last_synced), it.dayAndTime()) }
                Field(stringResource(R.string.waiting), "${store.waiting.size}")
                TextButton(store::sync, Modifier.padding(4.dp), enabled = !store.isSyncing) { Text(stringResource(if (store.isSyncing) R.string.syncing else R.string.sync_now)) }
            }
            store.trouble?.let { TroubleText(it) }
            Spacer(Modifier.height(8.dp))
            val possible = lock.isPossible(activity)
            Group {
                Row(Modifier.padding(16.dp, 12.dp), Arrangement.spacedBy(16.dp), androidx.compose.ui.Alignment.CenterVertically) {
                    Text(stringResource(R.string.ask_lock), Modifier.weight(1f))
                    Switch(isOn && possible, { lock.set(it, activity) { isOn = lock.isOn(activity) } }, enabled = possible)
                }
            }
            Note(stringResource(if (possible) R.string.lock_note else R.string.no_screen_lock))
            Spacer(Modifier.height(8.dp))
            OutlinedButton({ disconnecting = true }, Modifier.fillMaxWidth(), colors = ButtonDefaults.outlinedButtonColors(contentColor = MaterialTheme.colorScheme.error)) {
                Text(stringResource(R.string.disconnect))
            }
            Note(stringResource(R.string.disconnect_note))
        }
    }
    if (disconnecting) AlertDialog({ disconnecting = false },
        { TextButton({ disconnecting = false; store.unpair() }) { Text(stringResource(R.string.disconnect_confirm), color = MaterialTheme.colorScheme.error) } },
        dismissButton = { TextButton({ disconnecting = false }) { Text(stringResource(R.string.cancel)) } },
        title = { Text(stringResource(R.string.disconnect_question)) },
        text = { Text(if (store.waiting.isEmpty()) stringResource(R.string.disconnect_note) else stringResource(R.string.disconnect_loses, store.waiting.size)) })
}
