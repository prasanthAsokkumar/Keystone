import Foundation

/// An appointment's fields as both sides store them (S-044).
public struct CalendarFields: Equatable, Sendable {
    public var title: String
    public var place: String
    public var notes: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool

    public init(title: String, place: String = "", notes: String = "", start: Date, end: Date, isAllDay: Bool = false) {
        self.title = title
        self.place = place
        self.notes = notes
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
    }
}

/// An event in the chosen calendar of the Calendar app.
public struct CalendarEvent: Equatable, Sendable {
    /// EventKit's identifier for the event; stays the same across launches.
    public var key: String
    public var fields: CalendarFields
    public var modified: Date

    public init(key: String, fields: CalendarFields, modified: Date) {
        self.key = key
        self.fields = fields
        self.modified = modified
    }
}

/// A Keystone appointment as the sync sees it.
public struct LocalAppointment: Equatable, Sendable {
    /// The caller's own handle, handed back in the actions.
    public var id: Int
    /// The linked event, once synced.
    public var key: String?
    public var fields: CalendarFields
    public var updated: Date

    public init(id: Int, key: String?, fields: CalendarFields, updated: Date) {
        self.id = id
        self.key = key
        self.fields = fields
        self.updated = updated
    }
}

public enum CalendarSync {
    /// What one sync does. The caller carries these out on both sides.
    public enum Action: Equatable, Sendable {
        case createEvent(local: Int)
        case updateEvent(local: Int, key: String)
        case deleteEvent(key: String)
        case createAppointment(CalendarEvent)
        case updateAppointment(local: Int, CalendarEvent)
        case deleteAppointment(local: Int)
    }

    /// 30 days back to a year ahead: what a household plans with, and small enough to read at every change.
    public static func window(now: Date, calendar: Calendar = .current) -> (from: Date, to: Date) {
        let today = calendar.startOfDay(for: now)
        return (calendar.date(byAdding: .day, value: -30, to: today) ?? today,
                calendar.date(byAdding: .year, value: 1, to: today) ?? today)
    }

    /// Compares both sides inside the window. The later change wins; an event deleted in Calendar deletes the
    /// appointment, and an appointment deleted in Keystone (its key in `deletedKeys`) deletes the event.
    /// `events` must be the calendar's events in the window; appointments outside the window are left alone.
    public static func plan(local: [LocalAppointment], events: [CalendarEvent], deletedKeys: Set<String>,
                            window: (from: Date, to: Date)) -> [Action] {
        func inWindow(_ fields: CalendarFields) -> Bool { fields.end >= window.from && fields.start <= window.to }
        let byKey = Dictionary(events.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var actions: [Action] = []
        var linked = Set<String>()

        for appointment in local {
            guard let key = appointment.key else {
                if inWindow(appointment.fields) { actions.append(.createEvent(local: appointment.id)) }
                continue
            }
            linked.insert(key)
            guard let event = byKey[key] else {
                // Linked but gone from the calendar: deleted there (or moved out of the window there).
                if inWindow(appointment.fields) { actions.append(.deleteAppointment(local: appointment.id)) }
                continue
            }
            guard event.fields != appointment.fields else { continue }
            actions.append(appointment.updated > event.modified
                           ? .updateEvent(local: appointment.id, key: key)
                           : .updateAppointment(local: appointment.id, event))
        }
        for event in events where !linked.contains(event.key) {
            actions.append(deletedKeys.contains(event.key) ? .deleteEvent(key: event.key) : .createAppointment(event))
        }
        return actions
    }
}
