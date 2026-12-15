import Foundation
import SwiftData
import KeystoneKit

extension AppModel {
    /// The Overview's "This week" (S-038): appointments, tasks, bills, payments, notice deadlines, important dates and
    /// medicines running out on each of the next seven days. Unfinished things from before today sit on today.
    func thisWeek(today: Day = .today, now: Date = .now) -> WeekPlan {
        let last = today.adding(days: 6)
        var items: [WeekItem] = []

        for appointment in fetch(Appointment.self) where inView(appointment.member) && !appointment.time.hasPassed(now: now) {
            for offset in 0...6 {
                let day = today.adding(days: offset)
                guard appointment.time.isOn(day) else { continue }
                let time = appointment.isAllDay ? nil : appointment.start.formatted(date: .omitted, time: .shortened)
                items.append(WeekItem(kind: .appointment, day: day, title: appointment.title, time: time))
            }
        }
        for task in fetch(TaskItem.self) where !task.isDone && inView(task.member) {
            if let due = task.due, due <= last {
                items.append(WeekItem(kind: .task, day: due, title: task.title, carriesOver: true))
            }
        }
        for document in fetch(Document.self) where document.isOpenBill && inView(document.member) {
            if let due = document.nextDueDate, due <= last {
                items.append(WeekItem(kind: .bill, day: due, title: document.sender.isEmpty ? document.title : document.sender,
                                      carriesOver: true))
            }
        }
        let ledger = ledger(today: today)
        for time in Schedule.expand(ledger.records, from: today, to: last) where time.entry.kind != .transfer {
            let member = time.entry.id < ledger.entries.count ? ledger.entries[time.entry.id].member : nil
            guard inView(member) else { continue }
            items.append(WeekItem(kind: .payment, day: time.date, title: time.entry.description))
        }
        for contract in contracts where !isCancelling(contract) && inView(contract.member) {
            if let next = contract.nextDeadline(today: today), next.cancelBy <= last {
                items.append(WeekItem(kind: .deadline, day: next.cancelBy, title: String(localized: "Cancel \(contract.provider)")))
            }
        }
        for policy in policies where !isCancelling(policy) && inView(policy.member) {
            if let next = policy.nextDeadline(today: today), next.cancelBy <= last {
                items.append(WeekItem(kind: .deadline, day: next.cancelBy, title: String(localized: "Cancel \(policy.insurer)")))
            }
        }
        for date in importantDates where inView(date.member) {
            let next = date.next(today: today)
            if next <= last { items.append(WeekItem(kind: .deadline, day: next, title: date.title)) }
        }
        for medicine in fetch(Medicine.self) where !medicine.hasStopped(today: today) && inView(medicine.member) {
            if let out = medicine.supply.runsOutOn, out <= last {
                items.append(WeekItem(kind: .medicine, day: out, title: String(localized: "\(medicine.name) runs out"),
                                      carriesOver: true))
            }
        }
        return WeekPlan.build(items, today: today)
    }
}

extension AppModel {
    /// The Overview's "Coming up" (S-040): payments, appointments, bills not yet in the expenses, notice deadlines and
    /// important dates from tomorrow to three weeks ahead.
    func comingUp(today: Day = .today, now: Date = .now) -> [ComingUpItem] {
        let last = today.adding(days: ComingUp.days)
        var items: [ComingUpItem] = []
        func joined(_ parts: [String]) -> String { parts.filter { !$0.isEmpty }.joined(separator: " · ") }

        let ledger = ledger(today: today)
        for time in Schedule.expand(ledger.records, from: today.adding(days: 1), to: last) where time.entry.kind != .transfer {
            let member = time.entry.id < ledger.entries.count && !time.entry.isDebtPayment ? ledger.entries[time.entry.id].member : nil
            guard inView(member) else { continue }
            let detail = time.entry.isDebtPayment ? String(localized: "Debt")
                : joined([Categories.display(time.entry.category), member?.name ?? ""])
            items.append(ComingUpItem(kind: .payment, day: time.date, title: time.entry.description, detail: detail,
                                      amount: time.signedAmount))
        }
        for appointment in fetch(Appointment.self) where inView(appointment.member) && !appointment.time.hasPassed(now: now) {
            let time = appointment.isAllDay ? String(localized: "All day")
                : appointment.start.formatted(date: .omitted, time: .shortened)
            items.append(ComingUpItem(kind: .appointment, day: Day(appointment.start), title: appointment.title,
                                      detail: joined([appointment.place, appointment.member?.name ?? ""]), time: time))
        }
        // Bills already in the expenses come as payments; the others on their due date.
        for document in fetch(Document.self) where document.isOpenBill && inView(document.member)
            && document.expense == nil && !document.instalments.contains(where: { $0.expense != nil }) {
            guard let due = document.nextDueDate else { continue }
            items.append(ComingUpItem(kind: .bill, day: due,
                                      title: document.sender.isEmpty ? document.title : "\(document.sender): \(document.title)",
                                      detail: String(localized: "Bill to pay"), amount: -document.nextAmount))
        }
        for policy in policies where !isCancelling(policy) && inView(policy.member) && !policy.hasEnded(today: today) {
            if let next = policy.nextDeadline(today: today) {
                items.append(ComingUpItem(kind: .deadline, day: next.cancelBy, title: String(localized: "Last day to cancel \(policy.insurer)"),
                                          detail: String(localized: policy.kind.title)))
            }
        }
        for contract in contracts where !isCancelling(contract) && inView(contract.member) && !contract.hasEnded(today: today) {
            if let next = contract.nextDeadline(today: today) {
                items.append(ComingUpItem(kind: .deadline, day: next.cancelBy, title: String(localized: "Last day to cancel \(contract.provider)"),
                                          detail: String(localized: contract.kind.title)))
            }
        }
        for date in importantDates where inView(date.member) {
            items.append(ComingUpItem(kind: .date, day: date.next(today: today), title: date.title, detail: date.member?.name ?? ""))
        }
        return ComingUp.arrange(items, today: today)
    }
}
