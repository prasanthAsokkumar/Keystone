import Foundation
import Testing
@testable import KeystoneKit

struct ReminderTests {
    let today = Day(2026, 12, 4)
    var now: Date { Reminders.at(today, hour: 7) }

    @Test func idsAreStableAndPrefixed() {
        let slots: [ReminderSlot<Int>] =
            Reminders.bill("b1", due: Day(2026, 12, 10), hour: 8, 0)
            + Reminders.task("t1", due: Day(2026, 12, 10), hour: 8, 0)
            + Reminders.notice("p1", cancelBy: Day(2027, 3, 31), isContract: false, hour: 8, 0)
            + Reminders.notice("c1", cancelBy: Day(2027, 3, 31), isContract: true, hour: 8, 0)
            + Reminders.date("d1", on: Day(2027, 2, 13), leadDays: 60, hour: 8, 0)
            + Reminders.warranty("w1", until: Day(2027, 5, 1), hour: 8, 0)
            + Reminders.medicine("m1", runsOut: Day(2026, 12, 20), prescriptionUntil: Day(2027, 2, 1), hour: 8, 0)
            + Reminders.certificate("s1", due: Day(2026, 12, 7), hour: 8, 0)
            + Reminders.pillar3aDecember("Anna", year: 2026, hour: 8, 0)
        let prefixes = Set(slots.map { String($0.id.prefix { $0 != "-" }) })
        #expect(prefixes == ["bill", "task", "insurance", "contract", "date", "warranty", "medicine", "sick", "pillar3a"])
        #expect(Set(slots.map(\.id)).count == slots.count)
        let again = Reminders.bill("b1", due: Day(2026, 12, 10), hour: 8, 0)
        #expect(again.map(\.id) == ["bill-b1-before", "bill-b1-due"])
        #expect(Reminders.notice("p1", cancelBy: Day(2027, 3, 31), isContract: false, hour: 8, 0).map(\.id)
                == ["insurance-p1-20270331-30", "insurance-p1-20270331-7"])
    }

    @Test func atTheChosenHourOnTheRightDays() {
        let calendar = Calendar.current
        let bill = Reminders.bill("b1", due: Day(2026, 12, 10), hour: 9, 0)
        #expect(Day(bill[0].at) == Day(2026, 12, 9) && calendar.component(.hour, from: bill[0].at) == 9)
        let warranty = Reminders.warranty("w1", until: Day(2027, 1, 30), hour: 9, 0)
        #expect(Day(warranty[0].at) == Day(2026, 12, 31))
        let medicine = Reminders.medicine("m1", runsOut: Day(2026, 12, 20), prescriptionUntil: nil, hour: 9, 0)
        #expect(Day(medicine[0].at) == Day(2026, 12, 15))
    }

    @Test func monthEnd3aSkipsDecemberAndLaterYears() {
        let november = Reminders.pillar3aMonthEnd(today: Day(2026, 11, 4), year: 2026, hour: 8, 0)
        #expect(november.map(\.id) == ["pillar3a-month-2026-11"])
        #expect(Day(november[0].at) == Day(2026, 11, 28))
        #expect(Reminders.pillar3aMonthEnd(today: today, year: 2026, hour: 8, 0).isEmpty)
    }

    @Test func onlyTheNextSixtyStillAhead() {
        let slots = (0..<100).flatMap { Reminders.task("t\($0)", due: today.adding(days: $0 - 5), hour: 8, $0) }
        let plan = Reminders.plan(slots, now: now)
        #expect(plan.count == Reminders.maxPending)
        #expect(plan.allSatisfy { $0.at > now })
        #expect(plan.first?.payload == 5 && plan == plan.sorted { $0.at < $1.at })
    }
}

extension ReminderSlot: Equatable where Payload: Equatable {
    public static func == (a: ReminderSlot, b: ReminderSlot) -> Bool {
        a.id == b.id && a.at == b.at && a.kind == b.kind && a.payload == b.payload
    }
}
