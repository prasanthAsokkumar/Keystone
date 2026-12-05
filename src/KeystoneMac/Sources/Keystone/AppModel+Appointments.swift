import Foundation
import SwiftData
import KeystoneKit

/// How long before an appointment to be reminded.
enum ReminderLead: Int, CaseIterable, Identifiable {
    case none = -1, atStart = 0, fifteenMinutes = 15, oneHour = 60, oneDay = 1440, twoDays = 2880

    var id: Int { rawValue }
    var minutes: Int? { self == .none ? nil : rawValue }

    init(minutes: Int?) { self = minutes.flatMap(ReminderLead.init(rawValue:)) ?? (minutes == nil ? .none : .oneHour) }

    var title: String {
        switch self {
        case .none: String(localized: "No Reminder")
        case .atStart: String(localized: "At the Start")
        case .fifteenMinutes: String(localized: "15 Minutes Before")
        case .oneHour: String(localized: "1 Hour Before")
        case .oneDay: String(localized: "1 Day Before")
        case .twoDays: String(localized: "2 Days Before")
        }
    }
}

/// What the appointment form holds while someone types (S-043).
struct AppointmentDraft: Equatable {
    var editing: PersistentIdentifier?
    var title = ""
    var day = Day.today.date()
    var isAllDay = false
    var from = AppointmentDraft.time(9)
    var until = AppointmentDraft.time(10)
    var hasLastDay = false
    var lastDay = Day.today.date()
    var member: PersistentIdentifier?
    var place = ""
    var reminder = ReminderLead.oneHour
    var notes = ""
    var moreOpen = false
    var showErrors = false

    static func time(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }

    var titleError: String? {
        title.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Say what the appointment is.") : nil
    }
    var timeError: String? {
        guard let (start, end) = startEnd else { return nil }
        if isAllDay { return end < start ? String(localized: "The last day can’t be before the first.") : nil }
        return end <= start ? String(localized: "It has to end after it starts.") : nil
    }
    var isValid: Bool { titleError == nil && timeError == nil }

    /// The start and end as stored: times on the day, or midnights of the first and last day.
    var startEnd: (Date, Date)? {
        let calendar = Calendar.current
        let first = calendar.startOfDay(for: day)
        if isAllDay { return (first, calendar.startOfDay(for: hasLastDay ? lastDay : day)) }
        func on(_ time: Date) -> Date? {
            let parts = calendar.dateComponents([.hour, .minute], from: time)
            return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: first)
        }
        guard let start = on(from), let end = on(until) else { return nil }
        return (start, end)
    }

    init(member: PersistentIdentifier? = nil) {
        self.member = member
    }

    init(appointment: Appointment) {
        editing = appointment.persistentModelID
        title = appointment.title
        day = appointment.start
        isAllDay = appointment.isAllDay
        from = appointment.start
        until = appointment.end
        let calendar = Calendar.current
        hasLastDay = appointment.isAllDay && !calendar.isDate(appointment.start, inSameDayAs: appointment.end)
        lastDay = appointment.end
        member = appointment.member?.persistentModelID
        place = appointment.place
        reminder = ReminderLead(minutes: appointment.remindMinutesBefore)
        notes = appointment.notes
    }
}

enum AppointmentFilter: String, CaseIterable, Identifiable {
    case upcoming, past, all
    var id: String { rawValue }
    var title: String {
        switch self {
        case .upcoming: String(localized: "Upcoming")
        case .past: String(localized: "Past")
        case .all: String(localized: "All")
        }
    }
}

extension AppModel {
    func appointment(_ id: PersistentIdentifier?) -> Appointment? { id.flatMap { context.model(for: $0) as? Appointment } }

    /// Upcoming appointments that haven't ended, soonest first.
    func upcomingAppointments(now: Date = .now) -> [Appointment] {
        fetch(Appointment.self).filter { !$0.time.hasPassed(now: now) && inView($0.member) }.sorted { $0.start < $1.start }
    }

    func newAppointment() {
        closeForms()
        show(.appointments)
        appointmentForm = AppointmentDraft(member: personView)
    }

    func edit(_ appointment: Appointment) {
        closeForms()
        appointmentForm = AppointmentDraft(appointment: appointment)
    }

    @discardableResult
    func saveAppointmentForm() -> Appointment? {
        guard var draft = appointmentForm else { return nil }
        guard draft.isValid, let (start, end) = draft.startEnd else {
            draft.showErrors = true
            appointmentForm = draft
            return nil
        }
        let appointment = appointment(draft.editing) ?? {
            let created = Appointment(title: "", start: start, end: end)
            context.insert(created)
            return created
        }()
        appointment.title = draft.title.trimmingCharacters(in: .whitespaces)
        appointment.start = start
        appointment.end = end
        appointment.isAllDay = draft.isAllDay
        appointment.member = member(draft.member)
        appointment.place = draft.place.trimmingCharacters(in: .whitespaces)
        appointment.remindMinutesBefore = draft.reminder.minutes
        appointment.notes = draft.notes
        appointment.updatedAt = .now
        save()
        scheduleCalendarSync()
        appointmentForm = nil
        show(.appointments)
        highlighted = appointment.persistentModelID
        return appointment
    }

    func delete(_ appointment: Appointment) {
        if appointmentForm?.editing == appointment.persistentModelID { appointmentForm = nil }
        let c = (appointment.title, appointment.place, appointment.notes, appointment.start, appointment.end, appointment.isAllDay,
                 appointment.member, appointment.remindMinutesBefore, appointment.createdAt,
                 appointment.calendarID, appointment.calendarEventKey, appointment.syncedAt)
        context.delete(appointment)
        // Its event goes at the next sync too; Undo keeps it.
        if let key = c.10 { settings.deletedEventKeys.append(key) }
        save()
        scheduleCalendarSync()
        registerUndo(String(localized: "Delete Appointment"), notice: String(localized: "Deleted “\(c.0)”")) { model in
            if let key = c.10 { model.settings.deletedEventKeys.removeAll { $0 == key } }
            let a = Appointment(title: c.0, start: c.3, end: c.4, isAllDay: c.5)
            a.place = c.1; a.notes = c.2; a.member = c.6; a.remindMinutesBefore = c.7; a.createdAt = c.8
            a.calendarID = c.9; a.calendarEventKey = c.10; a.syncedAt = c.11
            model.context.insert(a)
            model.save()
            model.scheduleCalendarSync()
            model.notice = nil
        }
    }
}

extension Appointment {
    /// "Sunday · 19:00–20:00", "Thursday · all day" or "Thursday to 26 Dec 2026 · all day".
    @MainActor var whenText: String {
        let weekday = start.formatted(.dateTime.weekday(.wide))
        if isAllDay {
            if Calendar.current.isDate(start, inSameDayAs: end) { return String(localized: "\(weekday) · all day") }
            return String(localized: "\(weekday) to \(Formats.date(Day(end))) · all day")
        }
        let from = start.formatted(date: .omitted, time: .shortened)
        let until = end.formatted(date: .omitted, time: .shortened)
        return "\(weekday) · \(from)–\(until)"
    }
}
