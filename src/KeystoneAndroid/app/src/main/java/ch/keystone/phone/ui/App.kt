package ch.keystone.phone.ui

import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.PlaylistAddCheck
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.CreditCard
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.DocumentScanner
import androidx.compose.material.icons.outlined.MedicalServices
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.ShoppingCart
import androidx.compose.material.icons.outlined.WbSunny
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import ch.keystone.phone.PhoneLock
import ch.keystone.phone.PhoneStore
import ch.keystone.phone.PhoneStore.Screen
import ch.keystone.phone.R

private val light = lightColorScheme(
    primary = Color(0xFF047857), onPrimary = Color.White, primaryContainer = Color(0xFFCDEBDD), onPrimaryContainer = Color(0xFF036046),
    secondary = Color(0xFF4A635A), secondaryContainer = Color(0xFFD9ECE3), onSecondaryContainer = Color(0xFF036046), tertiary = Color(0xFF9A5B00),
    background = Color(0xFFF6F8F7), surface = Color(0xFFF6F8F7), surfaceContainerLowest = Color.White, surfaceContainerLow = Color.White,
    surfaceContainer = Color(0xFFECF1EE), surfaceContainerHigh = Color(0xFFE7EDEA), surfaceContainerHighest = Color(0xFFE1E8E4),
    surfaceVariant = Color(0xFFDDE5E1), onSurfaceVariant = Color(0xFF4B5751), outline = Color(0xFF77837D), outlineVariant = Color(0xFFD3DBD7),
)
private val dark = darkColorScheme(
    primary = Color(0xFF34D399), onPrimary = Color(0xFF00382A), primaryContainer = Color(0xFF036046), onPrimaryContainer = Color(0xFFCDEBDD),
    secondary = Color(0xFFB1CCC0), secondaryContainer = Color(0xFF1F4A3C), onSecondaryContainer = Color(0xFFCDEBDD), tertiary = Color(0xFFFBBF24),
    background = Color(0xFF0F1412), surface = Color(0xFF0F1412), surfaceContainerLowest = Color(0xFF0A0F0D), surfaceContainerLow = Color(0xFF1A211E),
    surfaceContainer = Color(0xFF1A211E), surfaceContainerHigh = Color(0xFF242C28), surfaceContainerHighest = Color(0xFF2F3733),
    surfaceVariant = Color(0xFF3F4945), onSurfaceVariant = Color(0xFFBCC8C2), outline = Color(0xFF87928C), outlineVariant = Color(0xFF38423D),
)

private enum class Place(val title: Int, val icon: ImageVector) {
    Today(R.string.today, Icons.Outlined.WbSunny), Appointments(R.string.appointments, Icons.Outlined.CalendarMonth),
    Shopping(R.string.shopping, Icons.Outlined.ShoppingCart),
    // Five fit: contracts share a place with the documents.
    Documents(R.string.documents, Icons.Outlined.Description), Emergency(R.string.emergency, Icons.Outlined.MedicalServices),
}

@Composable
fun KeystoneApp(store: PhoneStore, lock: PhoneLock) {
    MaterialTheme(if (isSystemInDarkTheme()) dark else light) {
        // Whoever just paired is there: no need to ask at once.
        var wasPaired by remember { mutableStateOf(store.isPaired) }
        LaunchedEffect(store.isPaired) { if (store.isPaired && !wasPaired) lock.justPaired(); wasPaired = store.isPaired }
        val kept = rememberSaveableStateHolder()
        Surface(Modifier.fillMaxSize()) {
            // Locked, nothing else exists, so no dialog or menu can show above it; what was typed is kept for later.
            if (store.isPaired && wasPaired && lock.isLocked) LockPage(lock) else kept.SaveableStateProvider("pages") { Pages(store, lock) }
        }
    }
}

@Composable
private fun Pages(store: PhoneStore, lock: PhoneLock) {
    val close = { store.screen = null }
    // The tab, the search and the scroll position wait while another page covers them.
    val covered = rememberSaveableStateHolder()
    if (store.paper != null) BackHandler { store.paper = null } else if (store.screen != null) BackHandler(onBack = close)
    val paper = store.paper
    when {
        paper != null -> PaperPage(store, paper)
        store.screen == Screen.ScanCode -> CodePage(close) { store.screen = null; store.pair(it) }
        !store.isPaired -> PairPage(store)
        store.screen == Screen.AddExpense -> ExpensePage(store, close)
        store.screen == Screen.AddTask -> TaskPage(store, close)
        store.screen == Screen.Appointment -> AppointmentPage(store, close)
        store.screen == Screen.ShoppingItem -> ShoppingItemPage(store, close)
        store.screen == Screen.Scan -> ScanPage(store, close)
        store.screen == Screen.Settings -> SettingsPage(store, lock, close)
        else -> covered.SaveableStateProvider("home") { Home(store) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Home(store: PhoneStore) {
    var place by rememberSaveable { mutableStateOf(Place.Today) }
    if (place != Place.Today) BackHandler { place = Place.Today }
    var adding by remember { mutableStateOf(false) }
    Scaffold(
        topBar = {
            TopAppBar(title = { Text(stringResource(place.title)) }, actions = {
                IconButton({ store.screen = Screen.Settings }) { Icon(Icons.Outlined.Settings, stringResource(R.string.settings)) }
            })
        },
        bottomBar = {
            NavigationBar {
                Place.entries.forEach {
                    NavigationBarItem(it == place, { place = it }, { Icon(it.icon, null) }, label = { Text(stringResource(it.title), maxLines = 1, softWrap = false, overflow = TextOverflow.Visible) })
                }
            }
        },
        floatingActionButton = {
            Box {
                FloatingActionButton({ adding = true }) { Icon(Icons.Filled.Add, stringResource(R.string.add)) }
                DropdownMenu(adding, { adding = false }) {
                    @Composable
                    fun item(title: Int, icon: ImageVector, screen: Screen) =
                        DropdownMenuItem({ Text(stringResource(title)) }, { adding = false; store.screen = screen }, leadingIcon = { Icon(icon, null) })
                    item(R.string.scan_letter, Icons.Outlined.DocumentScanner, Screen.Scan)
                    item(R.string.add_expense, Icons.Outlined.CreditCard, Screen.AddExpense)
                    item(R.string.add_task, Icons.AutoMirrored.Outlined.PlaylistAddCheck, Screen.AddTask)
                    if (store.data.takesAppointments) DropdownMenuItem({ Text(stringResource(R.string.add_appointment)) },
                        { adding = false; store.edit(null) }, leadingIcon = { Icon(Icons.Outlined.CalendarMonth, null) })
                    if (store.data.shopping != null) DropdownMenuItem({ Text(stringResource(R.string.add_to_shopping)) },
                        { adding = false; store.newWish() }, leadingIcon = { Icon(Icons.Outlined.ShoppingCart, null) })
                }
            }
        },
    ) { inside ->
        Box(Modifier.padding(inside)) {
            when (place) {
                Place.Today -> TodayPage(store)
                Place.Appointments -> AppointmentsPage(store)
                Place.Shopping -> ShoppingPage(store)
                Place.Documents -> PapersPage(store)
                Place.Emergency -> EmergencyPage(store.data)
            }
        }
    }
}

@Composable
private fun LockPage(lock: PhoneLock) {
    val activity = LocalActivity.current
    Column(Modifier.fillMaxSize(), Arrangement.spacedBy(24.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
        Icon(Icons.Filled.Lock, null, Modifier.size(40.dp), MaterialTheme.colorScheme.onSurfaceVariant)
        Button({ activity?.let(lock::unlock) }) { Text(stringResource(R.string.unlock)) }
    }
}
