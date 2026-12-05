import EventKit
import Foundation
import SwiftData
import KeystoneKit

extension AppModel {
    var syncCalendarID: String? { settings.syncCalendarID.isEmpty ? nil : settings.syncCalendarID }

    /// The chosen calendar's name, for the Calendar card and Settings.
    var syncCalendarName: String? {
        guard let id = syncCalendarID else { return nil }
        return calendarStore.calendars().first { $0.id == id }?.title
    }

    /// Turns sync on with a calendar (asking for access first), or off with nil.
    func useCalendar(_ id: String?) async {
        if let id {
            let allowed = calendarStore.hasAccess ? true : await calendarStore.requestAccess()
            guard allowed else {
                calendarSyncError = String(localized: "Keystone isn’t allowed to use your calendars. Allow it in System Settings ▸ Privacy & Security ▸ Calendars.")
                return
            }
            if settings.syncCalendarID != id {
                // Another calendar: appointments start over there, linked afresh.
                for appointment in fetch(Appointment.self) { appointment.calendarEventKey = nil; appointment.syncedAt = nil }
                settings.deletedEventKeys = []
            }
            settings.syncCalendarID = id
        } else {
            settings.syncCalendarID = ""
        }
        save()
        calendarSyncError = nil
        if id != nil { syncCalendar() }
    }

    /// Syncs once soon: after an appointment changes, the Calendar app reports a change, or the app starts.
    func scheduleCalendarSync(after delay: Duration = .seconds(1)) {
        guard syncCalendarID != nil else { return }
        calendarSyncTask?.cancel()
        calendarSyncTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.syncCalendar()
        }
    }

    /// Compares Keystone's appointments with the chosen calendar, 30 days back to a year ahead, and carries out the plan.
    func syncCalendar(now: Date = .now) {
        guard let calendarID = syncCalendarID else { return }
        guard calendarStore.hasAccess else {
            calendarSyncError = String(localized: "Keystone isn’t allowed to use your calendars. Allow it in System Settings ▸ Privacy & Security ▸ Calendars.")
            return
        }
        let window = CalendarSync.window(now: now)
        let appointments = fetch(Appointment.self)
        let local = appointments.enumerated().map { index, a in
            LocalAppointment(id: index, key: a.calendarEventKey, fields: a.calendarFields, updated: a.updatedAt)
        }
        let events = calendarStore.events(in: calendarID, from: window.from, to: window.to)
        let actions = CalendarSync.plan(local: local, events: events, deletedKeys: Set(settings.deletedEventKeys), window: window)
        var failed = 0
        for action in actions {
            do {
                switch action {
                case .createEvent(let i), .updateEvent(let i, _):
                    let appointment = appointments[i]
                    appointment.calendarEventKey = try calendarStore.save(appointment.calendarFields, key: appointment.calendarEventKey,
                                                                         in: calendarID)
                    appointment.calendarID = calendarID
                    appointment.syncedAt = now
                case .deleteEvent(let key):
                    try calendarStore.delete(key: key)
                case .createAppointment(let event):
                    let appointment = Appointment(title: "", start: event.fields.start, end: event.fields.end)
                    appointment.apply(event, calendarID: calendarID, now: now)
                    context.insert(appointment)
                case .updateAppointment(let i, let event):
                    appointments[i].apply(event, calendarID: calendarID, now: now)
                case .deleteAppointment(let i):
                    context.delete(appointments[i])
                }
            } catch {
                failed += 1
            }
        }
        settings.deletedEventKeys = []
        save()
        lastCalendarSync = now
        calendarSyncError = failed == 0 ? nil
            : (failed == 1 ? String(localized: "1 change couldn’t be saved in Calendar.")
                           : String(localized: "\(failed) changes couldn’t be saved in Calendar."))
    }

    /// Calendar reports changes (from the iPhone, the Calendar app) while Keystone runs.
    func watchCalendar() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleCalendarSync(after: .seconds(2)) }
        }
        scheduleCalendarSync(after: .zero)
    }
}

extension Appointment {
    var calendarFields: CalendarFields {
        CalendarFields(title: title, place: place, notes: notes, start: start, end: end, isAllDay: isAllDay)
    }

    /// Takes over an event's fields; its change time becomes ours, so the next sync sees nothing new on either side.
    func apply(_ event: CalendarEvent, calendarID: String, now: Date) {
        title = event.fields.title
        place = event.fields.place
        notes = event.fields.notes
        start = event.fields.start
        end = event.fields.end
        isAllDay = event.fields.isAllDay
        self.calendarID = calendarID
        calendarEventKey = event.key
        updatedAt = event.modified
        syncedAt = now
    }
}
