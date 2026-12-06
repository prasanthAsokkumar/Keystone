import Foundation
import Testing
@testable import KeystoneKit

struct WidgetDataTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return calendar
    }
    var now: Date { WidgetDates.parse("2026-12-06T10:00:00", calendar: calendar)! }

    func moment(_ date: String, start: String? = nil, allDay: Bool = false, appointment: Bool = false, language: String = "en") -> String? {
        var data = WidgetData.sample
        data.language = language
        return WidgetMoment.of(WidgetItem(title: "x", date: date, start: start, allDay: allDay), in: data, now: now,
                               isAppointment: appointment, calendar: calendar)?.text
    }

    @Test func daysAreSaidInWords() {
        #expect(moment("2026-12-05") == "Overdue")
        #expect(moment("2026-12-06") == "Today")
        #expect(moment("2026-12-07") == "Tomorrow")
        #expect(moment("2026-12-24") == "24 Dec")
    }

    @Test func appointmentsShowTheirTimeAndAreNeverOverdue() {
        #expect(moment("2026-12-06", start: "2026-12-06T09:30:00", appointment: true) == "Today · 09:30")
        #expect(moment("2026-12-08", allDay: true, appointment: true) == "8 Dec · All day")
        #expect(moment("2026-12-05", appointment: true) != "Overdue")
    }

    @Test func overdueAndSoonAreMarked() {
        let data = WidgetData.sample
        let overdue = WidgetMoment.of(WidgetItem(title: "x", date: "2026-12-01"), in: data, now: now, calendar: calendar)
        #expect(overdue?.isOverdue == true)
        let later = WidgetMoment.of(WidgetItem(title: "x", date: "2026-12-20"), in: data, now: now, calendar: calendar)
        #expect(later?.isSoon == false && later?.isOverdue == false)
    }

    @Test func theSummaryReadsBackAsWritten() throws {
        let json = try JSONEncoder().encode(WidgetData.sample)
        #expect(try JSONDecoder().decode(WidgetData.self, from: json) == WidgetData.sample)
    }

    @Test func theSampleHasEveryLabel() {
        #expect(WidgetData.labelKeys.allSatisfy { WidgetData.sample.labels[$0] != nil })
    }

    @Test func theFileIsNextToTheNativeAppsDatabase() {
        #expect(WidgetDates.file(home: "/Users/meier").path == "/Users/meier/Library/Application Support/KeystoneMac/widget.json")
    }
}
