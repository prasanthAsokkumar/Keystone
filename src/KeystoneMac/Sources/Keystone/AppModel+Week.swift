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
        for contract in contracts where inView(contract.member) {
            if let next = contract.nextDeadline(today: today), next.cancelBy <= last {
                items.append(WeekItem(kind: .deadline, day: next.cancelBy, title: String(localized: "Cancel \(contract.provider)")))
            }
        }
        for policy in policies where inView(policy.member) {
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
