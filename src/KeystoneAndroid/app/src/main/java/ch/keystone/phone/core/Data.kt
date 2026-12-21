package ch.keystone.phone.core

import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit
import java.util.Base64
import java.util.UUID
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonUnquotedLiteral
import kotlinx.serialization.json.jsonPrimitive

// What travels between the Mac and the phone (docs/PHONE-SYNC.md). Kinds stay text, so one the Mac adds later still shows.

val Json = kotlinx.serialization.json.Json { ignoreUnknownKeys = true; explicitNulls = false; encodeDefaults = true }

@Serializable
private class DayParts(val year: Int, val month: Int, val day: Int)

object DaySerializer : KSerializer<LocalDate> {
    override val descriptor = DayParts.serializer().descriptor
    override fun serialize(encoder: Encoder, value: LocalDate) =
        encoder.encodeSerializableValue(DayParts.serializer(), DayParts(value.year, value.monthValue, value.dayOfMonth))
    override fun deserialize(decoder: Decoder): LocalDate = decoder.decodeSerializableValue(DayParts.serializer()).let { LocalDate.of(it.year, it.month, it.day) }
}

object MomentSerializer : KSerializer<Instant> {
    override val descriptor = PrimitiveSerialDescriptor("Moment", PrimitiveKind.STRING)
    // The Mac reads whole seconds only.
    override fun serialize(encoder: Encoder, value: Instant) = encoder.encodeString(value.truncatedTo(ChronoUnit.SECONDS).toString())
    override fun deserialize(decoder: Decoder): Instant = Instant.parse(decoder.decodeString())
}

/** As a JSON number, digit by digit: never through a Double. */
object AmountSerializer : KSerializer<BigDecimal> {
    override val descriptor = PrimitiveSerialDescriptor("Amount", PrimitiveKind.DOUBLE)
    @OptIn(ExperimentalSerializationApi::class)
    override fun serialize(encoder: Encoder, value: BigDecimal) = (encoder as JsonEncoder).encodeJsonElement(JsonUnquotedLiteral(value.toPlainString()))
    override fun deserialize(decoder: Decoder) = BigDecimal((decoder as JsonDecoder).decodeJsonElement().jsonPrimitive.content)
}

object BytesSerializer : KSerializer<ByteArray> {
    override val descriptor = PrimitiveSerialDescriptor("Bytes", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: ByteArray) = encoder.encodeSerializableValue(String.serializer(), Base64.getEncoder().encodeToString(value))
    override fun deserialize(decoder: Decoder): ByteArray = Base64.getDecoder().decode(decoder.decodeString())
}

typealias Day = @Serializable(DaySerializer::class) LocalDate
typealias Moment = @Serializable(MomentSerializer::class) Instant
typealias Amount = @Serializable(AmountSerializer::class) BigDecimal
typealias Bytes = @Serializable(BytesSerializer::class) ByteArray

@Serializable
class Request(val kind: String, val name: String? = null, val changes: List<Change>? = null, val document: String? = null)

@Serializable
class Reply(
    /** removed, notFound, tooLarge or failed. */
    val problem: String? = null, val phone: String? = null, val key: Bytes? = null, val snapshot: Snapshot? = null,
    val done: List<String>? = null, val fileName: String? = null, val file: Bytes? = null,
)

/** Something done on the phone. The Mac applies each id once, however often it arrives. */
@Serializable
data class Change(
    val kind: Kind, val day: Day? = null, val target: String? = null, val due: Day? = null, val title: String? = null, val amount: Amount? = null,
    val category: String? = null, val person: String? = null, val fileName: String? = null, val file: Bytes? = null,
    // An appointment, whole: start and end for a timed one, day and lastDay for all day. remind: minutes before that the Mac reminds.
    val start: Moment? = null, val end: Moment? = null, val isAllDay: Boolean? = null, val lastDay: Day? = null, val place: String? = null,
    val notes: String? = null, val remind: Int? = null,
    // Upper case, as the Mac writes it back.
    val id: String = UUID.randomUUID().toString().uppercase(),
) {
    @Suppress("EnumEntryName")
    @Serializable
    enum class Kind { expense, task, taskDone, billPaid, scan, appointment, appointmentChanged, appointmentDeleted,
        shopping, shoppingChanged, shoppingBought, shoppingDeleted }
}

@Serializable
data class Snapshot(
    val madeAt: Moment, val person: String, val isAdmin: Boolean,
    val people: List<Person> = emptyList(), val documents: List<Paper> = emptyList(), val policies: List<Policy> = emptyList(),
    val contracts: List<Agreement> = emptyList(), val dates: List<DateItem> = emptyList(), val tasks: List<Job> = emptyList(),
    val appointments: List<Meeting> = emptyList(), val expenses: List<Expense> = emptyList(), val categories: List<String> = emptyList(),
    /** Whether the Mac takes appointments from the phone: one older than S-076 says nothing. */
    val takesAppointments: Boolean = false,
    /** The household's shopping list; null from a Mac older than S-087, which doesn't take changes to it either. */
    val shopping: List<Wish>? = null,
) {
    @Serializable
    data class Wish(val id: String, val name: String, val group: String = "other", val price: Amount? = null, val notes: String? = null,
                    val addedBy: String? = null, val boughtOn: Day? = null)
    @Serializable
    data class Person(val id: String, val name: String, val birthDate: Day? = null, val bloodType: String = "", val allergies: String = "",
                      val conditions: String = "", val familyDoctor: String = "", val emergencyContact: String = "", val medicines: List<String> = emptyList())
    @Serializable
    data class Paper(val id: String, val title: String, val sender: String, val kind: String, val owner: String? = null, val date: Day,
                     val hasFile: Boolean, val left: Amount? = null, val next: Amount? = null, val due: Day? = null)
    @Serializable
    data class Policy(val id: String, val insurer: String, val kind: String, val number: String, val owner: String? = null, val premium: Amount,
                      val every: String, val termEnd: Day? = null, val cancelBy: Day? = null)
    @Serializable
    data class Agreement(val id: String, val provider: String, val kind: String, val number: String, val owner: String? = null, val cost: Amount,
                         val every: String, val termEnd: Day? = null, val cancelBy: Day? = null)
    @Serializable
    data class DateItem(val id: String, val title: String, val kind: String, val owner: String? = null, val day: Day, val leadDays: Int)
    @Serializable
    data class Job(val id: String, val title: String, val due: Day? = null, val owner: String? = null)
    @Serializable
    data class Meeting(val id: String, val title: String, val place: String = "", val start: Moment, val end: Moment, val isAllDay: Boolean,
                       val owner: String? = null, val firstDay: Day? = null, val lastDay: Day? = null, val person: String? = null,
                       val notes: String? = null, val remind: Int? = null) {
        /** An all-day one keeps its days wherever the phone is; its start and end are the Mac's midnights. */
        fun starts(zone: ZoneId): ZonedDateTime = firstDay?.takeIf { isAllDay }?.atStartOfDay(zone) ?: start.atZone(zone)
        /** For an all-day one, the midnight its last day begins. */
        fun ends(zone: ZoneId): ZonedDateTime = lastDay?.takeIf { isAllDay }?.atStartOfDay(zone) ?: end.atZone(zone)
        fun hasPassed(now: ZonedDateTime) = (if (isAllDay) ends(now.zone).toLocalDate().plusDays(1).atStartOfDay(now.zone) else ends(now.zone)) <= now
    }
    @Serializable
    data class Expense(val id: String, val title: String, val category: String, val amount: Amount, val day: Day, val owner: String? = null)
}
