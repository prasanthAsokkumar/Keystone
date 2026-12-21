package ch.keystone.phone

import android.app.Application
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import ch.keystone.phone.core.Change
import ch.keystone.phone.core.Connection
import ch.keystone.phone.core.Json
import ch.keystone.phone.core.PairingCode
import ch.keystone.phone.core.Pdf
import ch.keystone.phone.core.Reply
import ch.keystone.phone.core.Request
import ch.keystone.phone.core.Snapshot
import ch.keystone.phone.core.applying
import java.io.IOException
import java.time.Instant
import java.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer

/** The phone's copy of the Mac's data and what waits to be sent. State changes on the main thread only. */
class PhoneStore(app: Application) : AndroidViewModel(app) {
    @Serializable
    private class Pairing(val phone: String, val service: String, val key: String)

    enum class Trouble { NotFound, BadCode, Refused, Removed, NotKept }
    enum class Screen { AddExpense, AddTask, Appointment, ShoppingItem, Scan, ScanCode, Settings }
    enum class FileTrouble { NoMac, Gone, TooLarge }

    class Paper(val title: String, val fileName: String, val data: ByteArray)

    private val vault = Vault(app)
    private val finder = MacFinder(app)

    private var pairing by mutableStateOf<Pairing?>(null)
    private var synced by mutableStateOf<Snapshot?>(null)
    var waiting by mutableStateOf<List<Change>>(emptyList()); private set
    var isSyncing by mutableStateOf(false); private set
    var trouble by mutableStateOf<Trouble?>(null); private set
    private var syncAgain = false

    private var shown by mutableStateOf<Screen?>(null)
    var screen: Screen?
        get() = shown
        set(value) { if (value != Screen.Scan) pages = emptyList(); shown = value }
    /** The appointment to change on that page; null for a new one. */
    var meeting by mutableStateOf<Snapshot.Meeting?>(null); private set
    fun edit(meeting: Snapshot.Meeting?) { this.meeting = meeting; screen = Screen.Appointment }
    /** The shopping item to change on that page; null for a new one. */
    var wish by mutableStateOf<Snapshot.Wish?>(null); private set
    fun edit(wish: Snapshot.Wish) { this.wish = wish; screen = Screen.ShoppingItem }
    fun newWish() { wish = null; screen = Screen.ShoppingItem }
    /** The letter being photographed, here so that it survives the lock. */
    var pages by mutableStateOf<List<Pdf.Page>>(emptyList())
    var scanProblem by mutableStateOf<Int?>(null)
    /** The document on show, and the one on its way. */
    var paper by mutableStateOf<Paper?>(null)
    var opening by mutableStateOf<String?>(null); private set
    var fileTrouble by mutableStateOf<FileTrouble?>(null)

    val isPaired get() = pairing != null
    val syncedAt: Instant? get() = synced?.madeAt
    /** What to show: the Mac's data with the waiting changes already in it. */
    val data: Snapshot get() = (synced ?: Snapshot(Instant.EPOCH, "", false)).applying(waiting)

    init { load() }

    private fun load() {
        pairing = read("pairing", Pairing.serializer())
        synced = read("data", Snapshot.serializer())
        waiting = read("waiting", ListSerializer(Change.serializer())).orEmpty()
    }

    /** Again once the phone is unlocked, if the files couldn't be read at the start. */
    fun loadIfNeeded() { if (pairing == null && vault.exists("pairing")) load() }

    private fun <T> read(name: String, type: KSerializer<T>): T? = vault.read(name)?.let {
        try { Json.decodeFromString(type, it.decodeToString()) } catch (_: IllegalArgumentException) { null }
    }

    private fun <T> write(name: String, type: KSerializer<T>, value: T) = vault.write(name, Json.encodeToString(type, value).toByteArray())

    private fun saveWaiting() = write("waiting", ListSerializer(Change.serializer()), waiting)

    private fun keep(snapshot: Snapshot) {
        synced = snapshot
        try { write("data", Snapshot.serializer(), snapshot) } catch (_: IOException) {} // Shown now, and synced again next time.
        // Opened papers stay for later, until the Mac no longer gives this phone the document.
        val known = snapshot.documents.map { it.id }.toSet()
        for (id in vault.names("papers")) if (id !in known) vault.remove("papers/$id")
    }

    // Pairing

    fun pair(text: String) {
        val code = PairingCode.from(text)
        if (code == null) { trouble = Trouble.BadCode; return }
        if (isSyncing) return
        viewModelScope.launch {
            isSyncing = true
            trouble = null
            try {
                val reply = connected(code.service, null, code.secret) { it.ask(Request("pair", name = Build.MODEL)) }
                val phone = reply.phone
                val key = reply.key
                val snapshot = reply.snapshot
                if (phone == null || key?.size != 32 || snapshot == null) { trouble = Trouble.BadCode; return@launch }
                val new = Pairing(phone, code.service, Base64.getEncoder().encodeToString(key))
                vault.wipe()
                write("pairing", Pairing.serializer(), new)
                keep(snapshot)
                pairing = new
            } catch (_: MacNotFound) { trouble = Trouble.NotFound } catch (_: IOException) { trouble = Trouble.BadCode } finally { isSyncing = false }
        }
    }

    /** Forgets the Mac and deletes everything from this phone. */
    fun unpair(because: Trouble? = null) {
        vault.wipe()
        pairing = null
        synced = null
        waiting = emptyList()
        screen = null
        meeting = null
        wish = null
        paper = null
        fileTrouble = null
        trouble = because
    }

    // Syncing

    private suspend fun <T> connected(service: String, phone: String?, secret: ByteArray, work: suspend (Connection) -> T): T {
        val link = finder.connect(service)
        return withContext(Dispatchers.IO) { link.use { it.open(phone, secret); work(it) } }
    }

    private suspend fun <T> connected(with: Pairing, work: suspend (Connection) -> T): T =
        connected(with.service, with.phone, Base64.getDecoder().decode(with.key), work)

    fun sync() {
        val pairing = pairing ?: return
        // Something added meanwhile goes in another round.
        if (isSyncing) { syncAgain = true; return }
        viewModelScope.launch {
            isSyncing = true
            try {
                connected(pairing) { link ->
                    // Scans go one at a time, each after the last arrived; the rest together, last, with the fresh data.
                    val rounds = waiting.filter { it.kind == Change.Kind.scan }.map { listOf(it) } + listOf(null)
                    for (round in rounds) {
                        val changes = round?.map { it.copy(file = vault.read("scans/${it.id}")) } ?: waiting.filter { it.kind != Change.Kind.scan }
                        val reply = link.ask(Request("sync", changes = changes))
                        if (!withContext(Dispatchers.Main) { take(reply, pairing) }) return@connected
                    }
                    withContext(Dispatchers.Main) { trouble = null }
                }
            } catch (_: MacNotFound) { trouble = Trouble.NotFound } catch (_: IOException) { trouble = Trouble.Refused } finally {
                isSyncing = false
                if (syncAgain) { syncAgain = false; if (trouble == null) sync() }
            }
        }
    }

    /** False when there is nothing more to say: this phone was removed, or disconnected meanwhile. */
    private fun take(reply: Reply, asked: Pairing): Boolean {
        if (pairing !== asked) return false
        if (reply.problem == "removed") { unpair(Trouble.Removed); return false }
        val snapshot = reply.snapshot ?: throw IOException("no data")
        val done = reply.done.orEmpty().map { it.uppercase() }.toSet()
        waiting = waiting.filter { it.id !in done }
        saveWaiting()
        done.forEach { vault.remove("scans/$it") }
        keep(snapshot)
        return true
    }

    /** Keeps a change and sends it when the Mac is there. */
    fun add(change: Change) {
        try {
            change.file?.let { vault.write("scans/${change.id}", it) }
            waiting = waiting + change.copy(file = null)
            saveWaiting()
        } catch (_: IOException) {
            waiting = waiting.filter { it.id != change.id }
            vault.remove("scans/${change.id}")
            trouble = Trouble.NotKept
            return
        }
        sync()
    }

    // Papers

    /** Shows the document's file: the copy kept here, else from the Mac. */
    fun open(document: Snapshot.Paper) {
        val pairing = pairing ?: return
        if (opening != null) return
        opening = document.id
        viewModelScope.launch {
            try {
                val folder = "papers/${document.id}"
                val kept = withContext(Dispatchers.IO) { vault.names(folder).firstOrNull()?.let { name -> vault.read("$folder/$name")?.let { name to it } } }
                val (name, data) = kept ?: run {
                    val reply = connected(pairing) { it.ask(Request("file", document = document.id)) }
                    val name = reply.fileName?.substringAfterLast('/')?.takeIf { it.isNotEmpty() && it != ".." }
                    val data = reply.file
                    if (name == null || data == null) {
                        fileTrouble = if (reply.problem == "tooLarge") FileTrouble.TooLarge else FileTrouble.Gone
                        return@launch
                    }
                    if (this@PhoneStore.pairing !== pairing) return@launch
                    try { withContext(Dispatchers.IO) { vault.write("$folder/$name", data) } } catch (_: IOException) {} // Shown, not kept.
                    name to data
                }
                paper = Paper(document.title, name, data)
            } catch (_: IOException) { fileTrouble = FileTrouble.NoMac } catch (_: OutOfMemoryError) { fileTrouble = FileTrouble.TooLarge } finally { opening = null }
        }
    }

    fun file(paper: Paper) = vault.open(paper.data)
}
