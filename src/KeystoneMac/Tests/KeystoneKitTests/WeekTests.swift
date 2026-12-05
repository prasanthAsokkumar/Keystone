import Testing
@testable import KeystoneKit

struct WeekTests {
    let today = Day(2026, 12, 4)

    @Test func sevenDaysFromToday() {
        let plan = WeekPlan.build([], today: today)
        #expect(plan.days.map(\.day) == (0..<7).map { today.adding(days: $0) })
        #expect(plan.isEmpty)
    }

    @Test func overdueThingsSitOnTodayAndPastOnesGo() {
        let plan = WeekPlan.build([
            WeekItem(kind: .task, day: Day(2026, 12, 1), title: "Water the plants", carriesOver: true),
            WeekItem(kind: .appointment, day: Day(2026, 12, 2), title: "Dentist", time: "14:00"),
            WeekItem(kind: .bill, day: Day(2026, 12, 8), title: "City Power"),
            WeekItem(kind: .payment, day: Day(2026, 12, 11), title: "Rent"),
        ], today: today)
        #expect(plan.days[0].items.map(\.title) == ["Water the plants"])
        #expect(plan.days[0].overdue == 1)
        #expect(plan.days[4].items.map(\.title) == ["City Power"])
        #expect(plan.count([.payment]) == 0)
        #expect(plan.count([.task, .bill]) == 2)
    }

    @Test func aDaySortsOverdueThenTimesThenKinds() {
        let plan = WeekPlan.build([
            WeekItem(kind: .bill, day: today, title: "Phone bill"),
            WeekItem(kind: .appointment, day: today, title: "Check-up", time: "09:00"),
            WeekItem(kind: .appointment, day: today, title: "Call", time: "08:00"),
            WeekItem(kind: .task, day: today.adding(days: -2), title: "Old task", carriesOver: true),
        ], today: today)
        #expect(plan.days[0].items.map(\.title) == ["Old task", "Call", "Check-up", "Phone bill"])
    }
}
