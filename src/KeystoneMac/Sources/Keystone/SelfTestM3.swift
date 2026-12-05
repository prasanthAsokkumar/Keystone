import AppKit
import Foundation
import SwiftData
import KeystoneKit

/// M3's checks, one block per story, after M2's.
extension SelfTest {
    static func runM3(_ model: AppModel) async {
        // S-041 Change or skip one time
        let start = Day.today.monthStart.adding(months: -2)
        let rent = Entry(summary: "Selftest rent", amount: 1000, kind: .expense, recurrence: .monthly, date: start)
        model.context.insert(rent)
        model.save()
        func total() -> Decimal {
            let ledger = Ledger(accounts: model.accounts, entries: [rent])
            return Schedule.expand(ledger.records, from: start, to: start.adding(months: 5)).reduce(0) { $0 + $1.amount }
        }
        check("S-041 six regular times before any change", total() == 6000)
        model.changeOneTime(rent)
        let next = model.entryForm?.changeDate
        check("S-041 Change One Time opens on the next time from today", next.map { $0 >= .today } == true && model.entryForm?.changesOpen == true)
        model.entryForm?.changeAmountText = "1500"
        model.entryForm?.applyChange()
        model.entryForm?.changeDate = start
        model.entryForm?.changeSkips = true
        model.entryForm?.applyChange()
        model.saveEntryForm()
        check("S-041 a changed amount counts and a skipped time is left out", rent.changes.count == 2 && total() == 5500)
        model.edit(rent)
        model.entryForm?.date = start.adding(days: 1).date()
        model.saveEntryForm()
        check("S-041 changes on dates the entry no longer has are dropped", rent.changes.isEmpty)
        model.context.delete(rent)
        model.save()
        model.selection = []

        // S-042 Tasks
        model.newTask()
        check("S-042 New Task opens Agenda ▸ Tasks", model.sidebar == .agenda && model.tab(of: .agenda) == .tasks)
        model.quickTask = QuickTask(title: "Selftest bins", due: .tomorrow, member: nil)
        let bins = model.addQuickTask()
        check("S-042 Return adds the quick-add task and empties the title",
              bins?.due == Day.today.adding(days: 1) && model.quickTask.title.isEmpty && model.quickTask.due == .tomorrow)
        if let bins {
            model.edit(bins)
            model.taskForm?.repeatRule = .weekly
            model.saveTaskForm()
            model.toggle(bins)
            let nextBins = model.fetch(TaskItem.self).filter { $0.title == "Selftest bins" && !$0.isDone }
            check("S-042 ticking a weekly task adds the next one a week after its due date",
                  bins.isDone && nextBins.count == 1 && nextBins.first?.due == Day.today.adding(days: 8))
            model.undoManager?.undo()
            check("S-042 Undo opens it again and takes the next one away",
                  !bins.isDone && model.fetch(TaskItem.self).filter { $0.title == "Selftest bins" }.count == 1)
            model.undoManager?.removeAllActions()
            model.delete(bins)
        }
        model.quickTask = QuickTask()
        model.notice = nil

        // S-038 This week
        let late = TaskItem(title: "Selftest late task", due: Day.today.adding(days: -3))
        model.context.insert(late)
        let soon = Appointment(title: "Selftest soon", start: Day.today.adding(days: 3).date().addingTimeInterval(10 * 3600),
                               end: Day.today.adding(days: 3).date().addingTimeInterval(11 * 3600))
        model.context.insert(soon)
        let far = TaskItem(title: "Selftest far task", due: Day.today.adding(days: 7))
        model.context.insert(far)
        model.save()
        let week = model.thisWeek()
        check("S-038 an overdue task sits on today", week.days[0].items.contains { $0.title == "Selftest late task" })
        check("S-038 an appointment shows on its day with its time",
              week.days[3].items.contains { $0.title == "Selftest soon" && $0.time != nil })
        check("S-038 the week ends after seven days", !week.days.flatMap(\.items).contains { $0.title == "Selftest far task" })
        // S-039 Needs your attention (the late task is still there)
        let lateLine = model.needsAttention().first { $0.kind == .task }
        check("S-039 an overdue task needs attention, in red", lateLine?.isUrgent == true
              && lateLine?.title.contains("overdue") == true)
        let warrantyEnding = Warranty(item: "Selftest kettle", purchased: Day.today.adding(months: -24).adding(days: 10))
        model.context.insert(warrantyEnding)
        model.save()
        let warrantyLine = model.needsAttention().first { $0.title.contains("Selftest kettle") }
        check("S-039 a warranty ending within a month needs attention", warrantyLine != nil)
        if let warrantyLine {
            model.open(warrantyLine.target)
            check("S-039 Open goes to the warranty's page and opens it",
                  model.tab(of: .contracts) == .warranties && model.warrantyForm?.editing == warrantyEnding.persistentModelID)
            model.closeForms()
        }
        model.setAttention(.warranty, shown: false)
        check("S-039 a hidden kind leaves the list and is remembered",
              !model.needsAttention().contains { $0.kind == .warranty } && model.settings.hiddenAttention == ["warranty"])
        model.setAttention(.warranty, shown: true)
        check("S-039 showing it again brings it back", model.needsAttention().contains { $0.kind == .warranty })
        // S-040 Coming up: the appointment in three days is there, the task beyond the week is not (it has no list here).
        let coming = model.comingUp()
        check("S-040 Coming up lists the next three weeks from tomorrow",
              coming.contains { $0.title == "Selftest soon" && $0.time != nil }
              && coming.allSatisfy { $0.day > .today && $0.day <= Day.today.adding(days: ComingUp.days) })
        model.context.delete(warrantyEnding)
        [late, far].forEach(model.context.delete)
        model.context.delete(soon)
        model.save()

        // S-043 Appointments
        model.newAppointment()
        check("S-043 New Appointment opens the form on Agenda ▸ Appointments",
              model.appointmentForm != nil && model.tab(of: .agenda) == .appointments)
        model.appointmentForm?.title = "Selftest viewing"
        model.appointmentForm?.day = Day.today.adding(days: 3).date()
        model.appointmentForm?.from = AppointmentDraft.time(17)
        model.appointmentForm?.until = AppointmentDraft.time(16)
        check("S-043 an end before the start is refused", model.saveAppointmentForm() == nil && model.appointmentForm?.timeError != nil)
        model.appointmentForm?.until = AppointmentDraft.time(18)
        model.appointmentForm?.reminder = .oneHour
        let viewing = model.saveAppointmentForm()
        check("S-043 a timed appointment is saved on its day with its reminder",
              viewing.map { Day($0.start) == Day.today.adding(days: 3) && $0.end > $0.start && $0.remindMinutesBefore == 60 } == true
              && model.upcomingAppointments().contains { $0 === viewing })
        if let viewing {
            model.edit(viewing)
            model.appointmentForm?.isAllDay = true
            model.appointmentForm?.hasLastDay = true
            model.appointmentForm?.lastDay = Day.today.adding(days: 4).date()
            model.saveAppointmentForm()
            check("S-043 an all-day appointment covers its days", viewing.isAllDay
                  && viewing.time.isOn(Day.today.adding(days: 4)) && !viewing.time.isOn(Day.today.adding(days: 5)))
            model.undoManager?.removeAllActions()
            model.delete(viewing)
        }
        model.notice = nil

        // S-044 Calendar sync, against the in-memory calendar of test stores
        if let memory = model.calendarStore as? MemoryCalendar {
            let near = Appointment(title: "Selftest physio", start: .now.addingTimeInterval(2 * 86_400),
                                   end: .now.addingTimeInterval(2 * 86_400 + 3600))
            let far = Appointment(title: "Selftest far away", start: .now.addingTimeInterval(400 * 86_400),
                                  end: .now.addingTimeInterval(400 * 86_400 + 3600))
            model.context.insert(near)
            model.context.insert(far)
            model.save()
            await model.useCalendar("memory")
            check("S-044 choosing a calendar sends the appointments in the window there, not those beyond a year",
                  model.syncCalendarID == "memory" && near.calendarEventKey.map { memory.events[$0] != nil } == true
                  && far.calendarEventKey == nil)
            model.context.delete(far)
            // At 10:00, not at the current time: late in the evening an hour from now ends after midnight (see FIXLOG).
            let phoneStart = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: .now.addingTimeInterval(5 * 86_400))!
            let phone = try? memory.save(CalendarFields(title: "Selftest from iPhone", start: phoneStart,
                                                        end: phoneStart.addingTimeInterval(3600)), key: nil, in: "memory")
            model.syncCalendar()
            let fromPhone = model.fetch(Appointment.self).first { $0.title == "Selftest from iPhone" }
            check("S-044 an event added in Calendar comes in", fromPhone != nil && fromPhone?.calendarEventKey == phone)
            if let fromPhone, let key = phone {
                memory.events[key]?.fields.place = "Riehen"
                memory.events[key]?.modified = .now.addingTimeInterval(60)
                model.syncCalendar()
                check("S-044 a later change in Calendar wins", fromPhone.place == "Riehen")
                model.edit(fromPhone)
                model.appointmentForm?.place = "Basel"
                model.saveAppointmentForm()
                fromPhone.updatedAt = .now.addingTimeInterval(120)
                model.syncCalendar()
                check("S-044 a later change in Keystone wins", memory.events[key]?.fields.place == "Basel")
                model.undoManager?.removeAllActions()
                model.delete(fromPhone)
                model.syncCalendar()
                check("S-044 deleting in Keystone deletes the event", memory.events[key] == nil)
            }
            if let other = model.fetch(Appointment.self).first(where: { $0.calendarEventKey != nil }), let key = other.calendarEventKey {
                let title = other.title
                memory.events[key] = nil
                model.syncCalendar()
                check("S-044 deleting in Calendar deletes the appointment", !model.fetch(Appointment.self).contains { $0.title == title })
            }
            await model.useCalendar(nil)
            model.calendarSyncTask?.cancel()
            model.notice = nil
        }
    }
}

extension SelfTest {
    /// S-045 Reminders, on the in-memory notifications of test stores.
    static func runReminders(_ model: AppModel) async {
        let version = model.dataVersion
        model.save()
        check("Saving tells the Overview cards to redraw", model.dataVersion == version + 1)
        guard let memory = model.notifications as? MemoryNotifications else { return }
        let bill = Document(title: "Selftest power bill", kind: .bill, date: .today)
        bill.amount = 120
        bill.dueDate = Day.today.adding(days: 3)
        model.context.insert(bill)
        model.save()
        await model.setReminders(on: true)
        let plan = memory.pending
        let prefixes = ["bill-", "task-", "insurance-", "contract-", "date-", "warranty-", "appointment-", "pillar3a-", "medicine-", "sick-"]
        check("S-045 turning reminders on schedules the bill the day before and on the day",
              plan.contains { $0.id == "bill-\(bill.uuid.uuidString)-before" } && plan.contains { $0.id == "bill-\(bill.uuid.uuidString)-due" })
        check("S-045 every id has a known prefix, none twice, all ahead, at most 60",
              plan.allSatisfy { id in prefixes.contains { id.id.hasPrefix($0) } } && Set(plan.map(\.id)).count == plan.count
              && plan.allSatisfy { $0.at > .now } && plan.count <= Reminders.maxPending)
        let again = model.reminderPlan().map(\.id)
        check("S-045 planning again gives the same ids", again == plan.map(\.id))
        model.settings.reminderHour = 9
        let nine = model.reminderPlan().first { $0.id.hasPrefix("bill-\(bill.uuid.uuidString)") }
        check("S-045 reminders come at the chosen hour", nine.map { Calendar.current.component(.hour, from: $0.at) } == 9)
        model.settings.reminderHour = 8
        bill.paidOn = .today
        model.save()
        await model.updateReminders()
        check("S-045 a paid bill is no longer reminded", !memory.pending.contains { $0.id.hasPrefix("bill-\(bill.uuid.uuidString)") })
        await model.setReminders(on: false)
        check("S-045 turning reminders off clears them", memory.pending.isEmpty)
        model.context.delete(bill)
        model.save()
    }
}
