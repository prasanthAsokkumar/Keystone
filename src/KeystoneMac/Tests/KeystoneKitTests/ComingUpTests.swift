import Testing
@testable import KeystoneKit

struct ComingUpTests {
    let today = Day(2026, 12, 4)

    @Test func threeWeeksFromTomorrow() {
        let items = [
            ComingUpItem(kind: .payment, day: today, title: "Today"),
            ComingUpItem(kind: .payment, day: today.adding(days: 1), title: "Tomorrow"),
            ComingUpItem(kind: .date, day: today.adding(days: 21), title: "Last day"),
            ComingUpItem(kind: .date, day: today.adding(days: 22), title: "Too far"),
        ]
        #expect(ComingUp.arrange(items, today: today).map(\.title) == ["Tomorrow", "Last day"])
    }

    @Test func byDayThenTimeThenKind() {
        let day = today.adding(days: 3)
        let items = [
            ComingUpItem(kind: .deadline, day: day, title: "Cancel"),
            ComingUpItem(kind: .payment, day: day, title: "Rent"),
            ComingUpItem(kind: .appointment, day: day, title: "Check-up", time: "09:00"),
            ComingUpItem(kind: .payment, day: today.adding(days: 2), title: "Earlier"),
        ]
        #expect(ComingUp.arrange(items, today: today).map(\.title) == ["Earlier", "Check-up", "Rent", "Cancel"])
    }

    @Test func totalsSplitIncomeAndSpending() {
        let items = [
            ComingUpItem(kind: .payment, day: today, title: "Salary", amount: 6000),
            ComingUpItem(kind: .payment, day: today, title: "Rent", amount: -2100),
            ComingUpItem(kind: .bill, day: today, title: "Power", amount: -186),
            ComingUpItem(kind: .date, day: today, title: "Passport"),
        ]
        let totals = ComingUp.totals(items)
        #expect(totals.income == 6000 && totals.spending == 2286)
    }
}
