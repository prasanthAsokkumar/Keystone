package ch.keystone.phone.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.outlined.ShoppingCart
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import ch.keystone.phone.PhoneStore
import ch.keystone.phone.R
import ch.keystone.phone.core.Change
import ch.keystone.phone.core.Money
import ch.keystone.phone.core.Snapshot
import java.time.LocalDate

/** As `ShoppingGroup` on the Mac, in the order of the list. */
private val groups = listOf("groceries", "supplies", "children", "home", "clothes", "other")

@StringRes
private fun groupTitle(group: String?): Int = when (group) {
    null -> R.string.group_by_name
    "groceries" -> R.string.category_groceries
    "supplies" -> R.string.group_supplies
    "children" -> R.string.group_children
    "home" -> R.string.group_home
    "clothes" -> R.string.group_clothes
    else -> R.string.group_other
}

/** The household's shopping list (S-087): everybody sees it whole, adds to it and ticks what is bought. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ShoppingPage(store: PhoneStore) {
    val list = store.data.shopping ?: return Empty(Icons.Outlined.ShoppingCart, stringResource(R.string.nothing_to_buy), stringResource(R.string.old_mac_shopping))
    var text by rememberSaveable { mutableStateOf("") }
    // The keyboard stays for the next item.
    val add = { if (text.isNotBlank()) store.add(Change(Change.Kind.shopping, title = text.trim())); text = "" }
    val open = list.filter { it.boughtOn == null }.groupBy { if (it.group in groups) it.group else "other" }
    val bought = list.filter { it.boughtOn != null }
    Column(Modifier.fillMaxSize()) {
        OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth().padding(horizontal = 16.dp), singleLine = true, shape = MaterialTheme.shapes.extraLarge,
            placeholder = { Text(stringResource(R.string.shopping_hint)) }, keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { if (text.isBlank()) defaultKeyboardAction(ImeAction.Done) else add() }),
            trailingIcon = { IconButton(add, enabled = text.isNotBlank()) { Icon(Icons.Filled.Add, stringResource(R.string.add_to_shopping)) } })
        PullToRefreshBox(false, store::sync) {
            if (list.isEmpty()) Empty(Icons.Outlined.ShoppingCart, stringResource(R.string.nothing_to_buy), stringResource(R.string.nothing_to_buy_text))
            else LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                groups.forEach { group ->
                    val rows = open[group] ?: return@forEach
                    item { SectionTitle(stringResource(groupTitle(group))) }
                    item { WishGroup(rows, store) }
                }
                if (bought.isNotEmpty()) {
                    item { SectionTitle(stringResource(R.string.bought)) }
                    item { WishGroup(bought, store) }
                }
            }
        }
    }
}

@Composable
private fun WishGroup(rows: List<Snapshot.Wish>, store: PhoneStore) = Group {
    rows.forEachIndexed { i, wish ->
        if (i > 0) Line()
        key(wish.id) { WishRow(wish, store) }
    }
}

@Composable
private fun WishRow(wish: Snapshot.Wish, store: PhoneStore) {
    val isBought = wish.boughtOn != null
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    val tick = stringResource(if (isBought) R.string.put_back else R.string.mark_bought)
    Row(Modifier.fillMaxWidth().clickable { store.edit(wish) }.heightIn(min = 56.dp).padding(4.dp, 0.dp, 16.dp, 0.dp), verticalAlignment = Alignment.CenterVertically) {
        Checkbox(isBought, { store.add(Change(Change.Kind.shoppingBought, LocalDate.now().takeIf { _ -> !isBought }, target = wish.id)) },
            Modifier.semantics { contentDescription = tick })
        Column(Modifier.weight(1f).padding(vertical = 8.dp)) {
            Text(wish.name, color = if (isBought) muted else LocalContentColor.current, textDecoration = if (isBought) TextDecoration.LineThrough else null)
            val detail = listOfNotNull(wish.notes, wish.addedBy).filter { it.isNotEmpty() }.joinToString(" · ")
            if (detail.isNotEmpty()) Text(detail, color = muted, style = MaterialTheme.typography.bodyMedium)
        }
        wish.price?.let { Text(Money.exact(it), Modifier.padding(start = 8.dp), muted) }
    }
}

/** Add to Shopping List, or change an item: with a group, a price and a note, for the sofa more than for the milk. */
@Composable
fun ShoppingItemPage(store: PhoneStore, close: () -> Unit) {
    val editing = store.wish
    var name by rememberSaveable { mutableStateOf(editing?.name.orEmpty()) }
    var group by rememberSaveable { mutableStateOf(editing?.group) }
    var priceText by rememberSaveable { mutableStateOf(editing?.price?.toPlainString().orEmpty()) }
    var notes by rememberSaveable { mutableStateOf(editing?.notes.orEmpty()) }
    val price = Money.parse(priceText)?.takeIf { it.signum() > 0 }
    val badPrice = priceText.isNotBlank() && price == null
    val save = {
        store.add(Change(if (editing == null) Change.Kind.shopping else Change.Kind.shoppingChanged, target = editing?.id, title = name.trim(), amount = price,
            category = group, notes = notes.trim()))
        close()
    }
    Form(stringResource(if (editing == null) R.string.add_to_shopping else R.string.shopping_item), close, name.isNotBlank() && !badPrice, save,
        if (editing == null) R.string.add else R.string.save, startsTyping = editing == null) { focus ->
        val sentences = KeyboardOptions(KeyboardCapitalization.Sentences)
        OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth().focusRequester(focus), label = { Text(stringResource(R.string.shopping_name)) }, singleLine = true, keyboardOptions = sentences)
        Choice(R.string.group, listOf<String?>(null) + groups, group, { stringResource(groupTitle(it)) }) { group = it }
        OutlinedTextField(priceText, { priceText = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.about_price)) }, isError = badPrice, singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
        OutlinedTextField(notes, { notes = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.shopping_notes)) }, minLines = 2, keyboardOptions = sentences)
        if (editing != null) OutlinedButton({ store.add(Change(Change.Kind.shoppingDeleted, target = editing.id)); close() }, Modifier.fillMaxWidth(),
            colors = ButtonDefaults.outlinedButtonColors(contentColor = MaterialTheme.colorScheme.error)) { Text(stringResource(R.string.delete_item)) }
    }
}
