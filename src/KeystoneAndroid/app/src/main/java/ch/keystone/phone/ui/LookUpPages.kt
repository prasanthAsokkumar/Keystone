package ch.keystone.phone.ui

import android.content.ActivityNotFoundException
import android.content.Intent
import android.telephony.PhoneNumberUtils
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Call
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Draw
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import ch.keystone.phone.PhoneStore
import ch.keystone.phone.PhoneStore.FileTrouble
import ch.keystone.phone.R
import ch.keystone.phone.core.Money
import ch.keystone.phone.core.Snapshot
import java.math.BigDecimal
import java.time.LocalDate

private val padding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp)

/** Documents and contracts, one at a time. */
@Composable
fun PapersPage(store: PhoneStore) {
    var showsContracts by rememberSaveable { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(16.dp, 0.dp, 16.dp, 8.dp)) {
            listOf(R.string.documents, R.string.contracts).forEachIndexed { i, title ->
                SegmentedButton(showsContracts == (i == 1), { showsContracts = i == 1 }, SegmentedButtonDefaults.itemShape(i, 2)) { Text(stringResource(title)) }
            }
        }
        if (showsContracts) ContractsPage(store.data) else DocumentsPage(store)
    }
}

/** Every paper this phone may see. The list is here; a file comes from the Mac when it's first opened. */
@Composable
fun DocumentsPage(store: PhoneStore) {
    val data = store.data
    var search by rememberSaveable { mutableStateOf("") }
    val resources = LocalResources.current
    val words = search.split(" ").filter { it.isNotBlank() }
    val papers = data.documents.filter { paper ->
        val texts = listOf(paper.title, paper.sender, paper.owner.orEmpty(), resources.getString(documentTitle(paper.kind)))
        words.all { word -> texts.any { it.contains(word, ignoreCase = true) } }
    }
    Column(Modifier.fillMaxSize()) {
        OutlinedTextField(search, { search = it }, Modifier.fillMaxWidth().padding(horizontal = 16.dp), singleLine = true,
            placeholder = { Text(stringResource(R.string.search_documents)) }, leadingIcon = { Icon(Icons.Filled.Search, null) },
            trailingIcon = { if (search.isNotEmpty()) IconButton({ search = "" }) { Icon(Icons.Filled.Close, stringResource(R.string.clear)) } },
            shape = MaterialTheme.shapes.extraLarge)
        if (papers.isEmpty()) Empty(Icons.Outlined.Description, stringResource(if (words.isEmpty()) R.string.no_documents else R.string.no_results),
            if (words.isEmpty()) stringResource(R.string.no_documents_text) else "“$search”")
        else LazyColumn(Modifier.fillMaxSize(), contentPadding = padding, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(papers, { it.id }) { paper ->
                Group {
                    Entry(documentIcon(paper.kind), paper.title,
                        listOfNotNull(paper.sender, paper.date.text(), paper.owner.takeIf { data.isAdmin }).filter { it.isNotEmpty() }.joinToString(" · "),
                        Modifier.clickable(paper.hasFile) { store.open(paper) }, busy = store.opening == paper.id) { paper.left?.let { Text(Money.exact(it)) } }
                }
            }
        }
    }
    store.fileTrouble?.let { trouble ->
        AlertDialog({ store.fileTrouble = null }, { TextButton({ store.fileTrouble = null }) { Text(stringResource(R.string.ok)) } },
            title = { Text(stringResource(R.string.cant_open)) },
            text = { Text(stringResource(when (trouble) { FileTrouble.NoMac -> R.string.needs_mac; FileTrouble.Gone -> R.string.gone; FileTrouble.TooLarge -> R.string.too_large_here })) })
    }
}

@Composable
private fun Entry(icon: ImageVector, title: String, detail: String, modifier: Modifier = Modifier, busy: Boolean = false, end: @Composable () -> Unit) =
    Row(modifier.fillMaxWidth().heightIn(min = 64.dp).padding(16.dp, 8.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        if (busy) CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp) else Icon(icon, null, tint = MaterialTheme.colorScheme.primary)
        Column(Modifier.weight(1f)) {
            Text(title)
            Text(detail, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
        }
        end()
    }

/** Insurance and contracts with their numbers, for a call or a counter. */
@Composable
fun ContractsPage(data: Snapshot) {
    if (data.policies.isEmpty() && data.contracts.isEmpty())
        return Empty(Icons.Outlined.Draw, stringResource(R.string.no_contracts), stringResource(R.string.no_contracts_text))
    LazyColumn(Modifier.fillMaxSize(), contentPadding = padding, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (data.policies.isNotEmpty()) item { SectionTitle(stringResource(R.string.insurance)) }
        items(data.policies, { it.id }) {
            Agreement(it.insurer, insuranceTitle(it.kind), insuranceIcon(it.kind), it.number, R.string.policy_number, it.owner.takeIf { _ -> data.isAdmin }, it.premium, it.every, it.termEnd, it.cancelBy)
        }
        if (data.contracts.isNotEmpty()) item { SectionTitle(stringResource(R.string.contracts)) }
        items(data.contracts, { it.id }) {
            Agreement(it.provider, contractTitle(it.kind), contractIcon(it.kind), it.number, R.string.customer_number, it.owner.takeIf { _ -> data.isAdmin }, it.cost, it.every, it.termEnd, it.cancelBy)
        }
        item { Note(stringResource(R.string.guide), Modifier.padding(top = 8.dp)) }
    }
}

@Composable
private fun Agreement(name: String, kind: Int, icon: ImageVector, number: String, numberTitle: Int, owner: String?, amount: BigDecimal, every: String,
                      end: LocalDate?, cancelBy: LocalDate?) = Group {
    var open by rememberSaveable { mutableStateOf(false) }
    Entry(icon, name, listOfNotNull(stringResource(kind), owner).joinToString(" · "), Modifier.clickable { open = !open }) {
        Icon(if (open) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    AnimatedVisibility(open) {
        Column {
            HorizontalDivider()
            if (number.isNotEmpty()) Field(stringResource(numberTitle), number)
            if (end != null) Field(stringResource(R.string.term_ends), end.text())
            if (cancelBy != null) Field(stringResource(R.string.cancel_by), cancelBy.text())
            if (amount.signum() > 0) Field(stringResource(R.string.cost), Money.exact(amount).let {
                when (every) {
                    "monthly" -> stringResource(R.string.per_monthly, it)
                    "quarterly" -> stringResource(R.string.per_quarterly, it)
                    "yearly" -> stringResource(R.string.per_yearly, it)
                    else -> it
                }
            })
        }
    }
}

/** What a doctor or ambulance asks for, without the Mac or the internet. */
@Composable
fun EmergencyPage(data: Snapshot) {
    if (data.people.isEmpty()) return Empty(Icons.Outlined.Person, stringResource(R.string.nobody), stringResource(R.string.nobody_text))
    LazyColumn(Modifier.fillMaxSize(), contentPadding = padding, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        data.people.forEach { person ->
            item { SectionTitle(person.name) }
            item {
                Group {
                    person.birthDate?.let { Field(stringResource(R.string.born), it.text()) }
                    if (person.bloodType.isNotEmpty()) Field(stringResource(R.string.blood_type), person.bloodType)
                    if (person.allergies.isNotEmpty()) Field(stringResource(R.string.allergies), person.allergies, important = true)
                    if (person.conditions.isNotEmpty()) Field(stringResource(R.string.conditions), person.conditions)
                    if (person.medicines.isNotEmpty()) Field(stringResource(R.string.medicines), person.medicines.joinToString("\n"))
                    Contact(R.string.family_doctor, person.familyDoctor)
                    Contact(R.string.emergency_contact, person.emergencyContact)
                }
            }
        }
    }
}

/** Name and phone are one text on the Mac; a number in it can be called. */
@Composable
private fun Contact(title: Int, value: String) {
    if (value.isEmpty()) return
    val context = LocalContext.current
    val number = phoneNumber(value) ?: return Field(stringResource(title), value, stacked = true)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) { Field(stringResource(title), value, stacked = true) }
        // Opens the phone app with the number filled in; calling stays the person's tap.
        FilledTonalIconButton({ try { context.startActivity(Intent(Intent.ACTION_DIAL, "tel:$number".toUri())) } catch (_: ActivityNotFoundException) {} }, Modifier.padding(end = 12.dp)) {
            Icon(Icons.Filled.Call, stringResource(R.string.call, value))
        }
    }
}

private fun phoneNumber(text: String): String? =
    Regex("""\+?[\d(][\d\s()/.\- ]{4,}\d""").findAll(text).map { PhoneNumberUtils.normalizeNumber(it.value) }.lastOrNull { it.length in 6..16 }
