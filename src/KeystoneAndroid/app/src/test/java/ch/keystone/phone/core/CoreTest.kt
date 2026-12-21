package ch.keystone.phone.core

import java.io.ByteArrayOutputStream
import java.io.File
import java.math.BigDecimal
import java.net.InetSocketAddress
import java.net.Socket
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assume.assumeTrue
import org.junit.Test

/** The same cases as PhoneTests.swift on the Mac. */
class CoreTest {
    private fun channels(phoneSecret: ByteArray, macSecret: ByteArray = phoneSecret): Pair<SealedChannel, SealedChannel> {
        val phone = Link.Opening("ID")
        val mac = Link.Opening()
        return phone.channel(phoneSecret, mac.frame) to mac.channel(macSecret, phone.frame, isMac = true)
    }

    @Test fun bothSidesReadEachOther() {
        val (phone, mac) = channels(Link.newSecret())
        assertEquals("a", mac.open(phone.seal("a".toByteArray())).decodeToString())
        assertEquals("b", mac.open(phone.seal("b".toByteArray())).decodeToString())
        assertEquals("c", phone.open(mac.seal("c".toByteArray())).decodeToString())
    }

    @Test fun aWrongKeyAChangedAndARepeatedMessageDoNotOpen() {
        val (stranger, mac) = channels(Link.newSecret(), Link.newSecret())
        assertThrows(LinkException::class.java) { mac.open(stranger.seal(byteArrayOf(1))) }
        val (phone, other) = channels(Link.newSecret())
        val first = phone.seal("first".toByteArray())
        assertThrows(LinkException::class.java) { other.open(first.clone().also { it[0] = (it[0].toInt() xor 1).toByte() }) }
        other.open(first)
        assertThrows(LinkException::class.java) { other.open(first) }
    }

    @Test fun aKeyOffTheCurveIsRefused() {
        val point = java.util.Base64.getEncoder().encodeToString(byteArrayOf(4) + ByteArray(64) { 7 })
        val hello = """{"version":1,"key":"$point"}""".toByteArray()
        assertThrows(LinkException::class.java) { Link.Opening().channel(Link.newSecret(), hello) }
        assertNotNull(Link.Opening().channel(Link.newSecret(), Link.Opening().frame))
    }

    @Test fun onlyPairingCodesAreTaken() {
        val code = PairingCode.from("keystone1:Keystone-1a2b:" + java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(ByteArray(32) { -5 }))!!
        assertEquals("Keystone-1a2b", code.service)
        assertArrayEquals(ByteArray(32) { -5 }, code.secret)
        assertNull(PairingCode.from("https://example.ch"))
        assertNull(PairingCode.from("keystone1:x:short"))
    }

    private val today = LocalDate.of(2026, 12, 16)
    private val snapshot = Snapshot(
        Instant.ofEpochSecond(1_800_000_000), "Anna Meier", false,
        documents = listOf(
            Snapshot.Paper("late", "Power", "IWB", "bill", null, today, true, BigDecimal(80), BigDecimal(80), today.minusDays(2)),
            Snapshot.Paper("parts", "Tax", "", "bill", null, today, false, BigDecimal("300.35"), BigDecimal("100.35"), today.plusDays(3)),
            Snapshot.Paper("far", "Later", "", "bill", null, today, false, BigDecimal(5), BigDecimal(5), today.plusDays(30)),
            Snapshot.Paper("letter", "Letter", "", "letter", null, today, true),
        ),
        tasks = listOf(Snapshot.Job("task", "Passport photo", today), Snapshot.Job("someday", "Sort the cellar")),
        policies = listOf(Snapshot.Policy("policy", "Mobiliar", "car", "1", null, BigDecimal(700), "yearly", null, today.plusDays(20))),
        dates = listOf(Snapshot.DateItem("soon", "Passport", "passport", null, today.plusDays(10), 60),
                       Snapshot.DateItem("notyet", "MFK", "mfk", null, today.plusDays(100), 30)),
    )

    @Test fun theFirstPageShowsWhatIsDueSoonestFirst() = assertEquals(listOf("late", "task", "parts", "soon", "policy"), snapshot.due(today).map { it.id })

    @Test fun anAppointmentShowsUntilItsLastDay() {
        val zone = ZoneId.of("Europe/Zurich")
        val trip = Snapshot.Meeting("trip", "Trip", "", Instant.parse("2026-12-14T08:00:00Z"), Instant.parse("2026-12-16T23:30:00Z"), true)
        val all = snapshot.copy(appointments = listOf(trip))
        assertEquals(today, all.due(today, zone).first { it.id == "trip" }.day)
        assertNotNull(all.due(today.plusDays(1), zone).firstOrNull { it.id == "trip" })
        assertNull(all.due(today.plusDays(2), zone).firstOrNull { it.id == "trip" })
    }

    @Test fun changesShowBeforeTheMacHasThem() {
        val changed = snapshot.applying(listOf(
            Change(Change.Kind.billPaid, today, "late"), Change(Change.Kind.billPaid, today, "parts"), Change(Change.Kind.taskDone, today, "task"),
            Change(Change.Kind.expense, today, title = "Bread", amount = BigDecimal("4.5"))))
        assertEquals(listOf("soon", "policy"), changed.due(today).map { it.id })
        assertNull(changed.documents[0].left)
        assertEquals(BigDecimal("200.00"), changed.documents[1].left)
        assertEquals("Anna Meier", changed.expenses.first().owner)
    }

    @Test fun appointmentsCanBeAddedChangedAndDeletedBeforeTheMacHasThem() {
        val zone = ZoneId.of("Europe/Zurich")
        val start = Instant.parse("2026-12-20T09:00:00Z")
        val visit = Change(Change.Kind.appointment, title = "Dentist", start = start, end = start.plusSeconds(1800), place = "Praxis")
        val moved = Change(Change.Kind.appointmentChanged, target = visit.id, title = "Trip", isAllDay = true, day = today, lastDay = today.plusDays(2))
        val added = snapshot.applying(listOf(visit)).appointments.single()
        assertEquals(listOf("Dentist", "Praxis", "Anna Meier", visit.id), listOf(added.title, added.place, added.owner, added.id))
        val after = snapshot.applying(listOf(visit, moved))
        assertEquals("Trip", after.upcoming(today.plusDays(2).atTime(23, 0).atZone(zone)).single().title)
        assert(after.upcoming(today.plusDays(3).atStartOfDay(zone)).isEmpty())
        assert(snapshot.applying(listOf(visit, moved, Change(Change.Kind.appointmentDeleted, target = visit.id))).appointments.isEmpty())
        assert(!visit.copy(end = start).isPossible() && !moved.copy(lastDay = today.minusDays(1)).isPossible())
    }

    @Test fun theShoppingListChangesBeforeTheMacHasIt() {
        val sofa = Snapshot.Wish("sofa", "Neues Sofa", "home", BigDecimal(1890))
        val list = snapshot.copy(shopping = listOf(sofa))
        val milk = Change(Change.Kind.shopping, title = "Milch")
        val added = list.applying(listOf(milk, Change(Change.Kind.shopping, title = " neues  SOFA "))).shopping!!
        assertEquals(listOf("sofa", milk.id), added.map { it.id })
        assertEquals("Anna Meier", added[1].addedBy)
        val done = list.applying(listOf(milk, Change(Change.Kind.shoppingBought, today, milk.id), Change(Change.Kind.shoppingDeleted, target = "sofa"),
            Change(Change.Kind.shopping, title = "milch"))).shopping!!
        assertEquals(listOf(today, null), done.map { it.boughtOn })
        val changed = list.applying(listOf(Change(Change.Kind.shoppingChanged, target = "sofa", title = "Ecksofa", category = "home", notes = "Grau"),
            Change(Change.Kind.shoppingBought, target = "sofa"))).shopping!!.single()
        assertEquals(sofa.copy(name = "Ecksofa", price = null, notes = "Grau"), changed)
        // An older Mac sends no list.
        assertNull(snapshot.applying(listOf(Change(Change.Kind.shoppingDeleted, target = "x"))).shopping)
    }

    @Test fun aWholeDayStaysTheSameDayAbroad() {
        val midnight = today.atStartOfDay(ZoneId.of("Europe/Zurich")).toInstant()
        val fair = Snapshot.Meeting("fair", "Fair", "", midnight, midnight, true, firstDay = today, lastDay = today)
        assertEquals(today, snapshot.copy(appointments = listOf(fair)).due(today, ZoneId.of("America/New_York")).first { it.id == "fair" }.day)
    }

    @Test fun amountsAndDaysArriveExactlyAndUnknownThingsDoNoHarm() {
        val text = Json.encodeToString(Snapshot.serializer(), snapshot)
        assertEquals(snapshot, Json.decodeFromString(Snapshot.serializer(), text))
        assert(""""left":300.35""" in text && """{"year":2026,"month":12,"day":16}""" in text)
        assertEquals("x", Json.decodeFromString(Reply.serializer(), """{"fileName":"x","later":{"a":1}}""").fileName)
    }

    @Test fun moneyReadsAndWritesAsOnTheMac() {
        assertEquals("CHF 1'234", Money.exact(BigDecimal("1234.00")))
        assertEquals("CHF 286.40", Money.exact(BigDecimal("286.4")))
        assertEquals("−CHF 5", Money.exact(BigDecimal(-5)))
        assertEquals(BigDecimal("1234.50"), Money.parse("1'234.50"))
        assertEquals(BigDecimal("12.5"), Money.parse("CHF 12,5"))
        listOf("", "abc", "1.234", "-5", "1.2.3").forEach { assertNull(it, Money.parse(it)) }
    }

    /**
     * The real Mac app: `KEYSTONE_PAIR=<code> KEYSTONE_PORT=<port>` of one started on a /tmp store with APP_PAIR="Anna Meier" and APP_SEED=1.
     */
    @Test fun itTalksToTheRealMac() {
        val code = System.getenv("KEYSTONE_PAIR")?.let(PairingCode::from)
        assumeTrue(code != null)
        fun connect() = Connection(Socket().apply { connect(InetSocketAddress("127.0.0.1", System.getenv("KEYSTONE_PORT")!!.toInt()), 5000) })
        val paired = connect().use { it.open(null, code!!.secret); it.ask(Request("pair", name = "Pixel")) }
        val first = paired.snapshot!!
        assertEquals("Anna Meier", first.person)
        assert(first.documents.isNotEmpty() && first.documents.all { it.owner == "Anna Meier" })
        val scan = ByteArray(2_000_000) { it.toByte() }
        val changes = listOf(Change(Change.Kind.expense, first.documents[0].date, title = "Selftest bread", amount = BigDecimal("4.55"), category = "Groceries"),
                             Change(Change.Kind.scan, fileName = "Scan.pdf", file = scan))
        connect().use { mac ->
            mac.open(paired.phone, paired.key!!)
            // Twice on purpose: it must count once.
            repeat(2) {
                val reply = mac.ask(Request("sync", changes = changes))
                assertEquals(changes.map { it.id }, reply.done)
                assertEquals(listOf(BigDecimal("4.55")), reply.snapshot!!.expenses.filter { it.title == "Selftest bread" }.map { it.amount })
            }
            val file = mac.ask(Request("file", document = first.documents.first { it.hasFile }.id))
            assert(file.file!!.isNotEmpty() && file.fileName!!.endsWith(".pdf"))
            assertEquals("notFound", mac.ask(Request("file", document = "someone else's")).problem)
        }
        assertThrows(java.io.IOException::class.java) { connect().use { it.open(paired.phone, Link.newSecret()); it.ask(Request("sync")) } }
        assertThrows(java.io.IOException::class.java) { connect().use { it.open(null, code!!.secret); it.ask(Request("pair")) } }
    }

    @Test fun photographedPagesMakeAPdf() {
        val image = java.awt.image.BufferedImage(300, 400, java.awt.image.BufferedImage.TYPE_INT_RGB)
        image.createGraphics().apply { color = java.awt.Color.ORANGE; fillRect(50, 50, 200, 100) }
        val jpeg = ByteArrayOutputStream().also { javax.imageio.ImageIO.write(image, "jpg", it) }.toByteArray()
        val pdf = Pdf.of(List(2) { Pdf.Page(jpeg, 300, 400) })
        assert(pdf.decodeToString(0, 8) == "%PDF-1.4" && pdf.size < jpeg.size * 2 + 2000)
        System.getenv("KEYSTONE_PDF")?.let { File(it).writeBytes(pdf) }
    }
}
