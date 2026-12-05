import Foundation
import Testing
@testable import KeystoneKit

struct CalendarSyncTests {
    let now = Date(timeIntervalSince1970: 1_796_000_000) // early December 2026
    var window: (from: Date, to: Date) { CalendarSync.window(now: now) }

    func fields(_ title: String, days: Double, place: String = "") -> CalendarFields {
        let start = now.addingTimeInterval(days * 86_400)
        return CalendarFields(title: title, place: place, start: start, end: start.addingTimeInterval(3600))
    }

    @Test func windowIsThirtyDaysBackToAYearAhead() {
        let w = window
        #expect(abs(w.from.timeIntervalSince(now) + 30 * 86_400) < 86_400)
        #expect(abs(w.to.timeIntervalSince(now) - 365 * 86_400) < 2 * 86_400)
    }

    @Test func newOnEachSideGoesToTheOther() {
        let local = [LocalAppointment(id: 1, key: nil, fields: fields("Check-up", days: 3), updated: now)]
        let events = [CalendarEvent(key: "e1", fields: fields("Parents' evening", days: 5), modified: now)]
        #expect(CalendarSync.plan(local: local, events: events, deletedKeys: [], window: window)
                == [.createEvent(local: 1), .createAppointment(events[0])])
    }

    @Test func outsideTheWindowIsLeftAlone() {
        let local = [LocalAppointment(id: 1, key: nil, fields: fields("Old", days: -40), updated: now),
                     LocalAppointment(id: 2, key: "gone", fields: fields("Far", days: 400), updated: now)]
        #expect(CalendarSync.plan(local: local, events: [], deletedKeys: [], window: window).isEmpty)
    }

    @Test func theLaterChangeWins() {
        let mine = fields("Dentist", days: 3, place: "Basel")
        let theirs = fields("Dentist", days: 3, place: "Riehen")
        let event = CalendarEvent(key: "e1", fields: theirs, modified: now)
        let newerHere = [LocalAppointment(id: 1, key: "e1", fields: mine, updated: now.addingTimeInterval(60))]
        let olderHere = [LocalAppointment(id: 1, key: "e1", fields: mine, updated: now.addingTimeInterval(-60))]
        #expect(CalendarSync.plan(local: newerHere, events: [event], deletedKeys: [], window: window)
                == [.updateEvent(local: 1, key: "e1")])
        #expect(CalendarSync.plan(local: olderHere, events: [event], deletedKeys: [], window: window)
                == [.updateAppointment(local: 1, event)])
    }

    @Test func unchangedNeedsNothing() {
        let same = fields("Dentist", days: 3)
        let local = [LocalAppointment(id: 1, key: "e1", fields: same, updated: now)]
        let events = [CalendarEvent(key: "e1", fields: same, modified: now.addingTimeInterval(600))]
        #expect(CalendarSync.plan(local: local, events: events, deletedKeys: [], window: window).isEmpty)
    }

    @Test func deletionsGoBothWays() {
        let local = [LocalAppointment(id: 1, key: "deletedThere", fields: fields("Yoga", days: 2), updated: now)]
        let events = [CalendarEvent(key: "deletedHere", fields: fields("Swim", days: 4), modified: now)]
        #expect(CalendarSync.plan(local: local, events: events, deletedKeys: ["deletedHere"], window: window)
                == [.deleteAppointment(local: 1), .deleteEvent(key: "deletedHere")])
    }
}
