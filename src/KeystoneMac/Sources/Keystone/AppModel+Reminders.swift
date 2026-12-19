import Foundation
import SwiftData
import KeystoneKit

/// Words a reminder of its kind: title and body.
typealias ReminderWording = (ReminderKind) -> (String, String)

extension AppModel {
    /// The reminders to schedule now, worded, soonest first, at most 60 (S-045). Household-wide, not the person view:
    /// notifications reach everyone at this Mac.
    func reminderPlan(now: Date = .now) -> [PlannedNotification] {
        let today = Day(now)
        let hour = settings.reminderHour
        var slots: [ReminderSlot<ReminderWording>] = []
        func key(_ date: Date) -> String { String(Int(date.timeIntervalSinceReferenceDate * 1000)) }
        func joined(_ parts: [String]) -> String { parts.filter { !$0.isEmpty }.joined(separator: " · ") }

        for document in fetch(Document.self) where document.isOpenBill {
            guard let due = document.nextDueDate else { continue }
            let what = document.sender.isEmpty ? document.title : "\(document.sender): \(document.title)"
            let body = "\(what), \(Money.text(document.nextAmount))"
            slots += Reminders.bill(document.uuid.uuidString, due: due, hour: hour) { kind in
                (kind == .billTomorrow ? String(localized: "Bill due tomorrow") : String(localized: "Bill due today"), body)
            }
        }
        for task in fetch(TaskItem.self) where !task.isDone {
            guard let due = task.due else { continue }
            slots += Reminders.task(key(task.createdAt), due: due, hour: hour) { _ in
                (String(localized: "Task due today"), joined([task.title, task.member?.name ?? ""]))
            }
        }
        for policy in policies where !isCancelling(policy) && !policy.hasEnded(today: today) {
            guard let next = policy.nextDeadline(today: today) else { continue }
            let who = joined([policy.insurer, String(localized: policy.kind.title), policy.member?.name ?? ""])
            slots += Reminders.notice(policy.uuid.uuidString, cancelBy: next.cancelBy, isContract: false, hour: hour) { kind in
                guard case .notice(let days) = kind else { return ("", "") }
                return (days == 1 ? String(localized: "Insurance notice deadline in 1 day")
                                  : String(localized: "Insurance notice deadline in \(days) days"),
                        String(localized: "\(who): to switch, your cancellation must arrive by \(Formats.date(next.cancelBy))."))
            }
        }
        for contract in contracts where !isCancelling(contract) && !contract.hasEnded(today: today) {
            guard let next = contract.nextDeadline(today: today) else { continue }
            let who = joined([contract.provider, String(localized: contract.kind.title), contract.member?.name ?? ""])
            slots += Reminders.notice(contract.uuid.uuidString, cancelBy: next.cancelBy, isContract: true, hour: hour) { kind in
                guard case .contractNotice(let days) = kind else { return ("", "") }
                return (days == 1 ? String(localized: "Contract notice deadline in 1 day")
                                  : String(localized: "Contract notice deadline in \(days) days"),
                        String(localized: "\(who): to cancel, your notice must arrive by \(Formats.date(next.cancelBy))."))
            }
        }
        for date in importantDates {
            let next = date.next(today: today)
            let what = joined([date.title, date.member?.name ?? ""])
            slots += Reminders.date(date.uuid.uuidString, on: next, leadDays: date.leadDays, hour: hour) { kind in
                kind == .dateBefore
                    ? (String(localized: "Coming up: \(what)"), String(localized: "Due on \(Formats.date(next))."))
                    : (String(localized: "Today: \(what)"), "")
            }
        }
        for warranty in warranties where warranty.until >= today {
            slots += Reminders.warranty(warranty.uuid.uuidString, until: warranty.until, hour: hour) { _ in
                (String(localized: "Warranty ends in a month: \(warranty.item)"),
                 String(localized: "If something is wrong with it, report it before \(Formats.date(warranty.until))."))
            }
        }
        for appointment in fetch(Appointment.self) where !appointment.time.hasPassed(now: now) {
            guard let at = appointment.time.remindAt(minutesBefore: appointment.remindMinutesBefore, allDayHour: hour) else { continue }
            let body = joined([appointment.whenText, appointment.place])
            slots += Reminders.appointment(key(appointment.createdAt), remindAt: at) { _ in (appointment.title, body) }
        }
        for medicine in fetch(Medicine.self) where !medicine.hasStopped(today: today) {
            let what = joined([medicine.name, medicine.member?.name ?? ""])
            let runsOut = medicine.supply.runsOutOn
            slots += Reminders.medicine(key(medicine.createdAt), runsOut: runsOut, prescriptionUntil: medicine.prescriptionUntil,
                                        hour: hour) { kind in
                if kind == .medicineRefill {
                    return (String(localized: "Running out soon: \(what)"),
                            String(localized: "Enough until \(Formats.date(runsOut ?? today)). Time to get a new pack."))
                }
                let until = Formats.date(medicine.prescriptionUntil ?? today)
                return (String(localized: "Prescription ends soon: \(what)"),
                        medicine.prescribedBy.isEmpty ? String(localized: "Valid until \(until). Ask the doctor for a new one.")
                                                      : String(localized: "Valid until \(until). Ask \(medicine.prescribedBy) for a new one."))
            }
        }
        for handled in handledCases where handled.stage(today: today) == .waiting {
            guard let on = handled.followUpOn, let sent = handled.sentOn else { continue }
            slots += Reminders.caseFollowUp(handled.uuid.uuidString, on: on, hour: hour) { _ in
                (String(localized: "No answer from \(handled.recipient) yet?"),
                 String(localized: "\(handled.kind.title), sent on \(Formats.date(sent)). Keystone can write a reminder letter."))
            }
        }
        let room = pillar3aYear(today: today).filter { $0.roomLeft > 0 }
        if let most = room.max(by: { $0.roomLeft < $1.roomLeft }) {
            slots += Reminders.pillar3aMonthEnd(today: today, year: today.year, hour: hour) { _ in
                (String(localized: "Anything left this month?"),
                 String(localized: "Pay it into pillar 3a: \(most.member.name) can still pay in \(Money.text(most.roomLeft)) this year."))
            }
        }
        for year in room {
            slots += Reminders.pillar3aDecember(year.member.uuid.uuidString, year: today.year, hour: hour) { _ in
                (String(localized: "Pillar 3a: \(Money.text(year.roomLeft)) left for \(year.member.name)"),
                 String(localized: "Pay it in by 31 December to deduct it from this year’s taxable income."))
            }
        }
        if policies.contains(where: { $0.kind == .healthBasic && !$0.hasEnded(today: today) }) {
            for year in [today.year, today.year + 1] where settings.deductiblesChecked < year + 1 {
                slots += Reminders.deductibleCheck(year: year, hour: hour) { _ in
                    (String(localized: "Is your deductible still right?"),
                     String(localized: "The premiums for \(String(year + 1)) are out. Change the deductible or the insurer by 30 November."))
                }
            }
        }
        return Reminders.plan(slots, now: now).map { slot in
            let (title, body) = slot.payload(slot.kind)
            return PlannedNotification(id: slot.id, at: slot.at, title: title, body: body)
        }
    }

    /// Plans and schedules again after a quiet moment, so a burst of saves schedules once.
    func scheduleReminders(after delay: Duration = .seconds(1.5)) {
        reminderTask?.cancel()
        reminderTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            await self.updateReminders()
        }
    }

    func updateReminders() async {
        // The widget shows the same things, so it is brought up to date with them.
        writeWidget()
        let plan = settings.remindersOn ? reminderPlan() : []
        plannedReminders = plan
        // Everyone at this Mac sees a notification, so with sign-ins on it doesn't say what or whose (S-071).
        await notifications.replace(with: !settings.signInsOn ? plan : plan.map {
            PlannedNotification(id: $0.id, at: $0.at, title: String(localized: "Something is due"),
                                body: String(localized: "Sign in to Keystone to see it."))
        })
    }

    /// Turns reminders on (asking macOS first) or off. False when macOS refused.
    @discardableResult
    func setReminders(on: Bool) async -> Bool {
        if on, !(await notifications.isAllowed()) {
            guard await notifications.requestPermission() else { return false }
        }
        settings.remindersOn = on
        save()
        await updateReminders()
        return true
    }
}
