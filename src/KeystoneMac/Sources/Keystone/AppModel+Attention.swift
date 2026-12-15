import Foundation
import SwiftData
import KeystoneKit

typealias AttentionLine = AttentionItem<ItemLink>

extension AppModel {
    /// The Overview's "Needs your attention" (S-039): what to deal with now, without the kinds switched off.
    func needsAttention(today: Day = .today, now: Date = .now) -> [AttentionLine] {
        var lines: [AttentionLine] = []
        func name(_ member: Member?) -> String { member?.name ?? "" }
        func joined(_ parts: [String]) -> String { parts.filter { !$0.isEmpty }.joined(separator: " · ") }
        func left(_ day: Day) -> String {
            let days = day.dayNumber - today.dayNumber
            return days == 0 ? String(localized: "today")
                : Formats.inflected(AttributedString(localized: "in ^[\(days) day](inflect: true)"))
        }

        // Bills: overdue ones in one line, this week's in another; one bill opens itself.
        let bills = fetch(Document.self).filter { $0.isOpenBill && inView($0.member) }
        for state in [AttentionWindow.BillState.overdue, .thisWeek] {
            let group = bills.filter { $0.nextDueDate.flatMap { AttentionWindow.bill(due: $0, today: today) } == state }
                .sorted { ($0.nextDueDate ?? today) < ($1.nextDueDate ?? today) }
            guard let first = group.first else { continue }
            let total = Money.text(group.reduce(Decimal(0)) { $0 + $1.nextAmount })
            let n = group.count
            let title = state == .overdue
                ? (n == 1 ? String(localized: "1 bill overdue · \(total)") : String(localized: "\(n) bills overdue · \(total)"))
                : (n == 1 ? String(localized: "1 bill due this week · \(total)") : String(localized: "\(n) bills due this week · \(total)"))
            var seen = Set<String>()
            let names = group.map { $0.sender.isEmpty ? $0.title : $0.sender }.filter { seen.insert($0).inserted }
            lines.append(AttentionLine(kind: .bill, title: title, detail: names.prefix(3).joined(separator: ", "),
                                       isUrgent: state == .overdue,
                                       target: n == 1 ? .document(first.persistentModelID) : .bills))
        }

        // Someone off sick: what is still to do.
        for leave in fetch(SickLeave.self) where leave.spell.isOngoing(today: today) && inView(leave.member) {
            let needsCertificate = leave.spell.needsCertificate(today: today, fromDay: leave.certificateFromDay)
            let todo = [leave.informed ? "" : String(localized: "tell work"),
                        needsCertificate ? String(localized: "certificate needed") : ""].filter { !$0.isEmpty }
            lines.append(AttentionLine(kind: .sick,
                                       title: String(localized: "\(name(leave.member)) is off sick · day \(leave.spell.days(today: today))"),
                                       detail: todo.isEmpty ? String(localized: "Work is told; get well soon")
                                                            : String(localized: "Still to do: \(todo.joined(separator: ", "))"),
                                       isUrgent: !todo.isEmpty, target: .sickLeave(leave.persistentModelID)))
        }

        // Tasks due today or before, in one line.
        let tasks = AppModel.ordered(fetch(TaskItem.self).filter {
            !$0.isDone && inView($0.member) && AttentionWindow.task(due: $0.due, today: today)
        })
        if let first = tasks.first {
            let late = tasks.filter { ($0.due ?? today) < today }.count
            var title = tasks.count == 1 ? String(localized: "1 task to do today") : String(localized: "\(tasks.count) tasks to do today")
            if late > 0 { title += " · " + String(localized: "\(late) overdue") }
            lines.append(AttentionLine(kind: .task, title: title, detail: tasks.prefix(3).map(\.title).joined(separator: ", "),
                                       isUrgent: late > 0,
                                       target: tasks.count == 1 ? .task(first.persistentModelID) : .tasks))
        }

        // Today's appointments that haven't ended.
        for appointment in fetch(Appointment.self).sorted(by: { $0.start < $1.start })
        where inView(appointment.member) && appointment.time.isOn(today) && !appointment.time.hasPassed(now: now) {
            let title = appointment.isAllDay
                ? String(localized: "Today: \(appointment.title)")
                : String(localized: "Today \(appointment.start.formatted(date: .omitted, time: .shortened)): \(appointment.title)")
            lines.append(AttentionLine(kind: .appointment, title: title, detail: joined([appointment.place, name(appointment.member)]),
                                       isUrgent: false, target: .appointment(appointment.persistentModelID)))
        }

        // Medicines running out or a prescription ending.
        for medicine in fetch(Medicine.self) where !medicine.hasStopped(today: today) && inView(medicine.member) {
            guard let alert = AttentionWindow.medicine(runsOut: medicine.supply.runsOutOn,
                                                       prescriptionUntil: medicine.prescriptionUntil, today: today) else { continue }
            let what = joined([medicine.name, medicine.strength]).replacingOccurrences(of: " · ", with: " ")
            let title: String, urgent: Bool
            switch alert {
            case .runsOut(let day):
                title = day < today ? String(localized: "\(what) has run out") : String(localized: "\(what) runs out \(Formats.date(day))")
                urgent = day.dayNumber - today.dayNumber <= 2
            case .prescriptionEnds(let day):
                title = String(localized: "Prescription for \(what) ends \(Formats.date(day))")
                urgent = false
            }
            lines.append(AttentionLine(kind: .medicine, title: title, detail: name(medicine.member), isUrgent: urgent,
                                       target: .medicine(medicine.persistentModelID)))
        }

        // Notice deadlines within 60 days: cancel now or it renews.
        for policy in policies where openCase(for: policy) == nil && inView(policy.member) && !policy.hasEnded(today: today) {
            guard let next = policy.nextDeadline(today: today), AttentionWindow.notice(cancelBy: next.cancelBy, today: today) else { continue }
            lines.append(AttentionLine(kind: .deadline,
                                       title: String(localized: "Cancel \(policy.insurer) by \(Formats.date(next.cancelBy))"),
                                       detail: joined([String(localized: policy.kind.title), left(next.cancelBy)]),
                                       isUrgent: next.cancelBy.dayNumber - today.dayNumber <= AttentionWindow.urgentNoticeDays,
                                       target: .policy(policy.persistentModelID)))
        }
        for contract in contracts where openCase(for: contract) == nil && inView(contract.member) && !contract.hasEnded(today: today) {
            guard let next = contract.nextDeadline(today: today), AttentionWindow.notice(cancelBy: next.cancelBy, today: today) else { continue }
            lines.append(AttentionLine(kind: .deadline,
                                       title: String(localized: "Cancel \(contract.provider) by \(Formats.date(next.cancelBy))"),
                                       detail: joined([String(localized: contract.kind.title), left(next.cancelBy)]),
                                       isUrgent: next.cancelBy.dayNumber - today.dayNumber <= AttentionWindow.urgentNoticeDays,
                                       target: .contract(contract.persistentModelID)))
        }

        // Letters to send, and answers to chase (S-066).
        for handled in handledCases where inView(handled.member) {
            switch handled.stage(today: today) {
            case .draft where CaseDates.draftNeedsAttention(arriveBy: handled.arriveBy, today: today):
                let postBy = handled.arriveBy.map(CaseDates.postBy(arriveBy:))
                lines.append(AttentionLine(kind: .followUp,
                                           title: handled.recipient.isEmpty ? String(localized: "Your letter isn’t sent yet")
                                               : String(localized: "Your letter to \(handled.recipient) isn’t sent yet"),
                                           detail: joined([handled.kind.title, postBy.map { $0 < today ? String(localized: "Post it today")
                                               : String(localized: "Post it by \(Formats.date($0))") } ?? ""]),
                                           isUrgent: postBy.map { $0.dayNumber - today.dayNumber <= 7 } ?? false,
                                           target: .handled(handled.persistentModelID)))
            case .waiting, .followUp:
                let late = handled.stage(today: today) == .followUp
                let paper = possibleAnswer(to: handled)
                guard late || paper != nil else { continue }
                lines.append(AttentionLine(kind: .followUp,
                                           title: paper.map { String(localized: "Is “\($0.title)” the answer from \(handled.recipient)?") }
                                               ?? (handled.answer != nil ? String(localized: "\(handled.recipient) answered. Decide what comes next")
                                                   : String(localized: "No answer from \(handled.recipient) yet")),
                                           detail: joined([handled.kind.title, handled.stageText(today: today)]),
                                           isUrgent: late && paper == nil, target: .handled(handled.persistentModelID)))
            default: break
            }
        }

        // Important dates inside their own lead time.
        for date in importantDates where inView(date.member) {
            let next = date.next(today: today)
            guard AttentionWindow.date(next: next, leadDays: date.leadDays, today: today) else { continue }
            lines.append(AttentionLine(kind: .date, title: String(localized: "\(date.title) on \(Formats.date(next))"),
                                       detail: joined([name(date.member), left(next)]),
                                       isUrgent: next.dayNumber - today.dayNumber <= 7, target: .date(date.persistentModelID)))
        }

        // Warranties ending within a month: the last chance to claim.
        for warranty in warranties where inView(warranty.member) && AttentionWindow.warranty(until: warranty.until, today: today) {
            lines.append(AttentionLine(kind: .warranty,
                                       title: String(localized: "Warranty for \(warranty.item) ends \(Formats.date(warranty.until))"),
                                       detail: joined([warranty.store, left(warranty.until)]), isUrgent: false,
                                       target: .warranty(warranty.persistentModelID)))
        }

        // Phone scans waiting in the inbox folder (S-053).
        if !inboxFiles.isEmpty {
            lines.append(AttentionLine(kind: .inbox, title: inboxTitle,
                                       detail: inboxDetail,
                                       isUrgent: false, target: .inbox))
        }

        return AttentionLine.arrange(lines, hidden: hiddenAttention)
    }

    /// The kinds switched off with the card's filter, kept with the household's settings.
    var hiddenAttention: Set<AttentionKind> {
        Set(settings.hiddenAttention.compactMap(AttentionKind.init(rawValue:)))
    }

    func setAttention(_ kind: AttentionKind, shown: Bool) {
        var hidden = hiddenAttention
        if shown { hidden.remove(kind) } else { hidden.insert(kind) }
        settings.hiddenAttention = AttentionKind.allCases.filter(hidden.contains).map(\.rawValue)
        save()
    }

}

extension AttentionKind {
    var title: String {
        switch self {
        case .bill: String(localized: "Bills")
        case .inbox: String(localized: "Inbox Scans")
        case .sick: String(localized: "Off Sick")
        case .task: String(localized: "Tasks")
        case .appointment: String(localized: "Today’s Appointments")
        case .medicine: String(localized: "Medicines")
        case .deadline: String(localized: "Notice Deadlines")
        case .followUp: String(localized: "Cases")
        case .date: String(localized: "Important Dates")
        case .warranty: String(localized: "Warranties")
        }
    }

    var symbol: String {
        switch self {
        case .bill: "doc.text"
        case .inbox: "tray"
        case .sick: "cross.case"
        case .task: "checklist"
        case .appointment: "calendar"
        case .medicine: "pills"
        case .deadline: "bell"
        case .followUp: "envelope"
        case .date: "calendar.badge.clock"
        case .warranty: "checkmark.seal"
        }
    }
}
