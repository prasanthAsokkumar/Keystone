package ch.keystone.phone.core

import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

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
            val first = meeting.start.atZone(zone).toLocalDate()
            val last = meeting.end.atZone(zone).toLocalDate()
            if (last < today || first > soon) continue
            add(Due(meeting.id, Due.Kind.Appointment(meeting.start, meeting.isAllDay), meeting.title, meeting.owner, maxOf(first, today)))
        }
        for (policy in policies) if (ahead(policy.cancelBy, NOTICE_DAYS)) add(Due(policy.id, Due.Kind.CancelPolicy, policy.insurer, policy.owner, policy.cancelBy!!))
        for (contract in contracts) if (ahead(contract.cancelBy, NOTICE_DAYS)) add(Due(contract.id, Due.Kind.CancelContract, contract.provider, contract.owner, contract.cancelBy!!))
        for (date in dates) if (ahead(date.day, date.leadDays.toLong())) add(Due(date.id, Due.Kind.Date(date.kind), date.title, date.owner, date.day))
    }.sortedWith(compareBy({ it.day }, { it.title }))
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
    }
}
