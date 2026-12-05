import EventKit
import Foundation
import KeystoneKit

/// A calendar people can pick to sync with.
struct CalendarChoice: Identifiable, Equatable {
    let id: String
    let title: String
    /// The account it belongs to: "iCloud", "On My Mac".
    let source: String
}

/// The Calendar app as the sync sees it (S-044). `MacCalendar` is EventKit; `MemoryCalendar` serves the self-test,
/// so the sync runs end to end without touching the person's real calendars.
@MainActor
protocol CalendarStore: AnyObject {
    var hasAccess: Bool { get }
    /// Asks once (macOS shows its own prompt); false when refused.
    func requestAccess() async -> Bool
    func calendars() -> [CalendarChoice]
    func events(in calendarID: String, from: Date, to: Date) -> [CalendarEvent]
    /// Creates (key nil) or changes an event; returns its key.
    func save(_ fields: CalendarFields, key: String?, in calendarID: String) throws -> String
    func delete(key: String) throws
}

@MainActor
final class MacCalendar: CalendarStore {
    private let store = EKEventStore()

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    func calendars() -> [CalendarChoice] {
        guard hasAccess else { return [] }
        return store.calendars(for: .event).filter(\.allowsContentModifications)
            .map { CalendarChoice(id: $0.calendarIdentifier, title: $0.title, source: $0.source.title) }
            .sorted { ($0.source, $0.title) < ($1.source, $1.title) }
    }

    func events(in calendarID: String, from: Date, to: Date) -> [CalendarEvent] {
        guard hasAccess, let calendar = store.calendar(withIdentifier: calendarID) else { return [] }
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: [calendar])
        // A repeating event comes once per time; Keystone keeps one appointment per event, its next time.
        var seen = Set<String>()
        return store.events(matching: predicate).compactMap { event in
            guard let key = event.calendarItemIdentifier as String?, seen.insert(key).inserted else { return nil }
            return CalendarEvent(key: key, fields: fields(of: event), modified: event.lastModifiedDate ?? .distantPast)
        }
    }

    func save(_ fields: CalendarFields, key: String?, in calendarID: String) throws -> String {
        let event = key.flatMap { store.calendarItem(withIdentifier: $0) as? EKEvent } ?? EKEvent(eventStore: store)
        if event.calendar == nil { event.calendar = store.calendar(withIdentifier: calendarID) }
        event.title = fields.title
        event.location = fields.place.isEmpty ? nil : fields.place
        event.notes = fields.notes.isEmpty ? nil : fields.notes
        event.isAllDay = fields.isAllDay
        event.startDate = fields.start
        event.endDate = fields.end
        try store.save(event, span: .thisEvent, commit: true)
        return event.calendarItemIdentifier
    }

    func delete(key: String) throws {
        guard let event = store.calendarItem(withIdentifier: key) as? EKEvent else { return }
        try store.remove(event, span: .thisEvent, commit: true)
    }

    /// Keystone keeps an all-day appointment as the midnights of its first and last day; EventKit ends it a moment
    /// before the next midnight. Seconds are dropped so both sides compare equal.
    private func fields(of event: EKEvent) -> CalendarFields {
        let calendar = Calendar.current
        func whole(_ date: Date) -> Date { Date(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate.rounded(.down)) }
        var end = whole(event.endDate)
        if event.isAllDay {
            end = calendar.startOfDay(for: end > event.startDate ? end.addingTimeInterval(-1) : end)
        }
        return CalendarFields(title: event.title ?? "", place: event.location ?? "", notes: event.notes ?? "",
                              start: whole(event.startDate), end: end, isAllDay: event.isAllDay)
    }
}

/// An in-memory calendar for the self-test.
@MainActor
final class MemoryCalendar: CalendarStore {
    var events: [String: CalendarEvent] = [:]
    private var next = 0

    var hasAccess: Bool { true }
    func requestAccess() async -> Bool { true }
    func calendars() -> [CalendarChoice] { [CalendarChoice(id: "memory", title: "Family", source: "On My Mac")] }

    func events(in calendarID: String, from: Date, to: Date) -> [CalendarEvent] {
        events.values.filter { $0.fields.end >= from && $0.fields.start <= to }.sorted { $0.key < $1.key }
    }

    func save(_ fields: CalendarFields, key: String?, in calendarID: String) throws -> String {
        let key = key ?? { next += 1; return "memory-\(next)" }()
        events[key] = CalendarEvent(key: key, fields: fields, modified: .now)
        return key
    }

    func delete(key: String) throws { events[key] = nil }
}
