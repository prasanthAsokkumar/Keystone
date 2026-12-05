import Foundation
import Testing
@testable import KeystoneKit

struct AppointmentTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return c
    }()

    func at(_ day: Day, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day.date(calendar: calendar))!
    }

    @Test func timedAppointmentPassesAtItsEnd() {
        let time = AppointmentTime(start: at(Day(2026, 12, 10), 9), end: at(Day(2026, 12, 10), 9, 30), isAllDay: false)
        #expect(!time.hasPassed(now: at(Day(2026, 12, 10), 9, 29), calendar: calendar))
        #expect(time.hasPassed(now: at(Day(2026, 12, 10), 9, 30), calendar: calendar))
        #expect(time.isOn(Day(2026, 12, 10), calendar: calendar))
        #expect(!time.isOn(Day(2026, 12, 11), calendar: calendar))
    }

    @Test func allDayCoversEveryDayToItsLast() {
        let time = AppointmentTime(start: at(Day(2026, 12, 24), 0), end: at(Day(2026, 12, 26), 0), isAllDay: true)
        #expect(time.isOn(Day(2026, 12, 24), calendar: calendar) && time.isOn(Day(2026, 12, 26), calendar: calendar))
        #expect(!time.isOn(Day(2026, 12, 27), calendar: calendar))
        #expect(!time.hasPassed(now: at(Day(2026, 12, 26), 23), calendar: calendar))
        #expect(time.hasPassed(now: at(Day(2026, 12, 27), 0), calendar: calendar))
    }

    @Test func remindersCountFromTheStartOrTheMorning() {
        let timed = AppointmentTime(start: at(Day(2026, 12, 10), 9), end: at(Day(2026, 12, 10), 10), isAllDay: false)
        #expect(timed.remindAt(minutesBefore: 60, calendar: calendar) == at(Day(2026, 12, 10), 8))
        #expect(timed.remindAt(minutesBefore: nil, calendar: calendar) == nil)
        let allDay = AppointmentTime(start: at(Day(2026, 12, 24), 0), end: at(Day(2026, 12, 24), 0), isAllDay: true)
        #expect(allDay.remindAt(minutesBefore: 24 * 60, allDayHour: 8, calendar: calendar) == at(Day(2026, 12, 23), 8))
    }
}
