package ch.keystone.phone.core

import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

/** One line of the first page. */
data class Due(val id: String, val kind: Kind, val title: String, val owner: String?, val day: LocalDate) {
    sealed interface Kind {
        data class Bill(val amount: BigDecimal) : Kind
        data object Task : Kind
        data class Appointment(val start: Instant, val isAllDay: Boolean) : Kind
        data object CancelPolicy : Kind
        data object CancelContract : Kind
        data class Date(val kind: String) : Kind
    }
}

/** The Mac's windows (`AttentionWindow` in KeystoneKit). */
private const val BILL_DAYS = 7L
private const val NOTICE_DAYS = 60L

/** What to deal with, soonest first, worked out on the phone from today: the same rule as `PhoneSnapshot.due` on the Mac. */
fun Snapshot.due(today: LocalDate, zone: ZoneId = ZoneId.systemDefault()): List<Due> {
    val soon = today.plusDays(BILL_DAYS)
    fun ahead(day: LocalDate?, days: Long) = day != null && day >= today && day <= today.plusDays(days)
    return buildList {
        for (paper in documents) {
            val due = paper.due ?: continue
            if ((paper.left ?: BigDecimal.ZERO) <= BigDecimal.ZERO || due > soon) continue
            add(Due(paper.id, Due.Kind.Bill(paper.next ?: paper.left!!), paper.sender.ifEmpty { paper.title }, paper.owner, due))
        }
        for (task in tasks) if (task.due != null && task.due <= soon) add(Due(task.id, Due.Kind.Task, task.title, task.owner, task.due))
        for (meeting in appointments) {
            val first = meeting.starts(zone).toLocalDate()
            val last = meeting.ends(zone).toLocalDate()
            if (last < today || first > soon) continue
            add(Due(meeting.id, Due.Kind.Appointment(meeting.start, meeting.isAllDay), meeting.title, meeting.owner, maxOf(first, today)))
        }
        for (policy in policies) if (ahead(policy.cancelBy, NOTICE_DAYS)) add(Due(policy.id, Due.Kind.CancelPolicy, policy.insurer, policy.owner, policy.cancelBy!!))
        for (contract in contracts) if (ahead(contract.cancelBy, NOTICE_DAYS)) add(Due(contract.id, Due.Kind.CancelContract, contract.provider, contract.owner, contract.cancelBy!!))
        for (date in dates) if (ahead(date.day, date.leadDays.toLong())) add(Due(date.id, Due.Kind.Date(date.kind), date.title, date.owner, date.day))
    }.sortedWith(compareBy({ it.day }, { it.title }))
}

/** Appointments that haven't ended, soonest first. */
fun Snapshot.upcoming(now: ZonedDateTime = ZonedDateTime.now()): List<Snapshot.Meeting> =
    appointments.filter { !it.hasPassed(now) }.sortedWith(compareBy({ it.starts(now.zone).toInstant() }, { it.title }))

/** Whether the appointment has a time, and doesn't end before it starts. */
fun Change.isPossible(): Boolean = if (isAllDay == true) day != null && (lastDay ?: day) >= day else start != null && end != null && end > start

private fun Change.meeting(id: String, owner: String?, zone: ZoneId = ZoneId.systemDefault()): Snapshot.Meeting {
    val last = lastDay ?: day
    return Snapshot.Meeting(id, title.orEmpty(), place.orEmpty(), start ?: day!!.atStartOfDay(zone).toInstant(), end ?: last!!.atStartOfDay(zone).toInstant(),
        isAllDay == true, owner, day, last, person, notes, remind)
}

/** The snapshot as it will look once the Mac has these changes, so the phone shows them at once. */
fun Snapshot.applying(changes: List<Change>): Snapshot = changes.fold(this) { now, change ->
    val owner = if (isAdmin) people.firstOrNull { it.id == change.person }?.name else person
    when (change.kind) {
        Change.Kind.expense -> now.copy(expenses = listOf(Snapshot.Expense(change.id, change.title.orEmpty(), change.category.orEmpty(),
            change.amount ?: BigDecimal.ZERO, change.day ?: LocalDate.now(), owner)) + now.expenses)
        Change.Kind.task -> now.copy(tasks = now.tasks + Snapshot.Job(change.id, change.title.orEmpty(), change.day, owner))
        Change.Kind.taskDone -> now.copy(tasks = now.tasks.filter { it.id != change.target })
        // The next part's day and amount come with the next sync.
        Change.Kind.billPaid -> now.copy(documents = now.documents.map { paper ->
            if (paper.id != change.target) return@map paper
            val total = paper.left ?: BigDecimal.ZERO
            paper.copy(left = (total - (paper.next ?: total)).takeIf { it > BigDecimal.ZERO }, next = null, due = null)
        })
        Change.Kind.scan -> now
        Change.Kind.appointment -> if (change.isPossible()) now.copy(appointments = now.appointments + change.meeting(change.id, owner)) else now
        Change.Kind.appointmentChanged -> if (!change.isPossible()) now
            else now.copy(appointments = now.appointments.map { if (it.id == change.target) change.meeting(it.id, owner) else it })
        Change.Kind.shopping -> {
            val name = change.title.orEmpty()
            val list = now.shopping.orEmpty()
            // What is on the list already stays there once; the Mac puts a new one in its group.
            if (list.any { it.boughtOn == null && it.name.shoppingKey() == name.shoppingKey() }) now
            else now.copy(shopping = list + Snapshot.Wish(change.id, name, change.category ?: "other", change.amount, change.notes, now.person.ifEmpty { null }))
        }
        Change.Kind.shoppingChanged -> now.copy(shopping = now.shopping?.map {
            if (it.id == change.target) it.copy(name = change.title.orEmpty(), group = change.category ?: "other", price = change.amount, notes = change.notes) else it
        })
        Change.Kind.shoppingBought -> now.copy(shopping = now.shopping?.map { if (it.id == change.target) it.copy(boughtOn = change.day) else it })
        Change.Kind.shoppingDeleted -> now.copy(shopping = now.shopping?.filter { it.id != change.target })
        Change.Kind.appointmentDeleted -> now.copy(appointments = now.appointments.filter { it.id != change.target })
    }
}

/** The same thing however it's written, as `Shopping.key` on the Mac. */
private fun String.shoppingKey(): String =
    java.text.Normalizer.normalize(this, java.text.Normalizer.Form.NFD).replace(Regex("\\p{M}+"), "").lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
