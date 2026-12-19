import Foundation
import Testing
@testable import KeystoneKit

@Suite("Where the money goes, as a pie")
struct SpendingSplitTests {
    let today = Day(2026, 12, 19)

    private func expense(_ id: Int, _ name: String, _ category: String, _ amount: Decimal, _ date: Day, _ every: Recurrence = .oneTime,
                         kind: EntryKind = .expense) -> EntryRecord {
        EntryRecord(id: id, description: name, category: category, amount: amount, kind: kind, recurrence: every, date: date)
    }

    @Test func periodsEndTodayAtTheLatest() {
        func days(_ period: SpendingPeriod) -> [Day] {
            let days = period.days(today: today)
            return [days.from, days.to]
        }
        #expect(days(.thisMonth) == [Day(2026, 12, 1), today])
        #expect(days(.lastMonth) == [Day(2026, 11, 1), Day(2026, 11, 30)])
        #expect(days(.year) == [Day(2025, 12, 20), today])
    }

    @Test func countsSpendingOnly() {
        let entries = [expense(0, "Rent", "Rent", 2_000, Day(2026, 1, 1), .monthly), expense(1, "Shop", " ", 500, Day(2026, 12, 3)),
                       expense(2, "Later", "Other", 900, Day(2026, 12, 24)), expense(3, "Salary", "Salary", 7_000, Day(2026, 12, 1), kind: .income),
                       expense(4, "Savings", "", 800, Day(2026, 12, 2), kind: .transfer)]
        let split = SpendingSplit(SpendingSplit.categories(entries, from: Day(2026, 12, 1), to: today))
        #expect(split.total == 2_500)
        #expect(split.slices.map(\.name) == ["Rent", YearReport.uncategorized])
        #expect(split.slices.map(\.share) == [0.8, 0.2])
    }

    private func categories(_ count: Int) -> [YearReport.Category] {
        let entries = (0..<count).map { expense($0, "", "C\($0)", Decimal(100 - $0), today) }
        return SpendingSplit.categories(entries, from: today, to: today)
    }

    @Test func manySmallOnesGoTogether() throws {
        #expect(SpendingSplit(categories(8)).slices.allSatisfy { $0.color != nil })
        let split = SpendingSplit(categories(12))
        #expect(split.slices.count == 8)
        let rest = try #require(split.slices.last)
        #expect(rest.name == nil && rest.parts.count == 5 && rest.amount == 455)
        #expect(split.slices.reduce(Decimal(0)) { $0 + $1.amount } == split.total)
        #expect(abs(split.slices.reduce(0) { $0 + $1.share } - 1) < 0.000_001)
    }

    @Test func aCategoryKeepsItsColor() {
        let split = SpendingSplit(categories(3), ranking: ["C2", "X", "C0"])
        #expect(split.slices.map(\.name) == ["C0", "C1", "C2"])
        #expect(split.slices.map(\.color) == [2, 1, 0])
        #expect(split.around.map(\.name) == ["C2", "C1", "C0"])
        for count in 1...12 {
            let colors = SpendingSplit(categories(count), ranking: ["C5", "C9", "C1"]).slices.compactMap(\.color)
            #expect(Set(colors).count == colors.count && colors.allSatisfy { (0..<8).contains($0) })
        }
    }

    @Test func findsTheSliceUnderThePointer() {
        let split = SpendingSplit(SpendingSplit.categories([expense(0, "", "A", 75, today), expense(1, "", "B", 25, today)], from: today, to: today))
        #expect(split.slice(at: 0)?.name == "A" && split.slice(at: 0.74)?.name == "A")
        #expect(split.slice(at: 0.76)?.name == "B" && split.slice(at: 1)?.name == "B")
        #expect(SpendingSplit([]).slice(at: 0.5) == nil)
    }

    @Test func listsWhatWasPaidInACategory() {
        let entries = [expense(0, "Rent", "Rent", 2_000, Day(2026, 1, 1), .monthly), expense(1, "Garage", "Rent", 150, Day(2026, 11, 3)),
                       expense(2, "Shop", "Groceries", 90, Day(2026, 11, 3))]
        let paid = SpendingSplit.payments(entries, in: "Rent", from: Day(2026, 10, 1), to: today)
        #expect(paid.map(\.name) == ["Rent", "Garage"] && paid.map(\.times) == [3, 1] && paid.map(\.amount) == [6_000, 150])
        #expect(paid.map(\.last) == [Day(2026, 12, 1), Day(2026, 11, 3)])
    }
}
