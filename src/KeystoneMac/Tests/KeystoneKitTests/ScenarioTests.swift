import Foundation
import Testing
@testable import KeystoneKit

struct ScenarioTests {
    let today = Day(2026, 12, 6)
    let salary = EntryRecord(id: 0, description: "Salary Anna", amount: 4100, kind: .income, recurrence: .monthly, date: Day(2025, 10, 25))
    let rent = EntryRecord(id: 1, description: "Rent", amount: 2400, kind: .expense, recurrence: .monthly, date: Day(2025, 1, 1))
    var records: [EntryRecord] { [salary, rent] }
    func id(_ key: String) -> Int? { ["salary": 0, "rent": 1][key] }

    func times(_ records: [EntryRecord], _ from: Day, _ to: Day) -> [Occurrence] { Schedule.expand(records, from: from, to: to) }

    @Test func aShareRunsFromItsDateOnKeepingTheDayOfTheMonth() {
        let change = ScenarioChange(kind: .share, from: Day(2027, 1, 1), entryKey: "salary", percent: 80)
        let applied = Scenario.apply(records, changes: [change], id: id)
        let salaries = times(applied, Day(2026, 12, 1), Day(2027, 2, 28)).filter { $0.entry.kind == .income }
        #expect(salaries.map(\.date) == [Day(2026, 12, 25), Day(2027, 1, 25), Day(2027, 2, 25)])
        #expect(salaries.map(\.amount) == [4100, 3280, 3280])
    }

    @Test func stopEndsItTheDayBefore() {
        let change = ScenarioChange(kind: .stop, from: Day(2027, 3, 1), entryKey: "rent")
        let applied = Scenario.apply(records, changes: [change], id: id)
        let rents = times(applied, Day(2027, 1, 1), Day(2027, 6, 30)).filter { $0.entry.kind == .expense }
        #expect(rents.map(\.date) == [Day(2027, 1, 1), Day(2027, 2, 1)])
    }

    @Test func newAmountsAreAddedWithTheirDirection() {
        let daycare = ScenarioChange(kind: .addMonthly, from: Day(2027, 8, 1), amount: 1800, description: "Daycare")
        let car = ScenarioChange(kind: .addOnce, from: Day(2027, 4, 15), amount: 25000, description: "Car")
        let bonus = ScenarioChange(kind: .addOnce, from: Day(2027, 3, 31), amount: 5000, isIncome: true)
        let applied = Scenario.apply(records, changes: [daycare, car, bonus], id: id)
        #expect(applied.count == 5)
        #expect(Set(applied.map(\.id)).count == 5)
        #expect(applied.contains { $0.description == "Daycare" && $0.recurrence == .monthly && $0.kind == .expense })
        #expect(applied.contains { $0.amount == 5000 && $0.kind == .income && $0.recurrence == .oneTime })
    }

    @Test func theRealEntriesAndUnknownKeysAreLeftAlone() {
        let gone = ScenarioChange(kind: .stop, from: Day(2027, 1, 1), entryKey: "deleted entry")
        #expect(Scenario.apply(records, changes: [gone], id: id) == records)
        #expect(Scenario.apply(records, changes: [], id: id) == records)
    }

    @Test func aChangedMonthGivesWayButASkippedOneStaysSkipped() {
        var salary = salary
        salary.changes = [Day(2027, 2, 25): Decimal(5000), Day(2027, 3, 25): Decimal?.none]
        let change = ScenarioChange(kind: .share, from: Day(2027, 1, 1), entryKey: "salary", percent: 50)
        let applied = Scenario.apply([salary, rent], changes: [change], id: id)
        let salaries = times(applied, Day(2027, 1, 1), Day(2027, 4, 30)).filter { $0.entry.kind == .income }
        #expect(salaries.map(\.amount) == [2050, 2050, 2050])
        #expect(!salaries.contains { $0.date == Day(2027, 3, 25) })
    }

    @Test func lessIncomeShortensTheRunway() {
        let now = Runway.calculate(startingBalance: 20000, entries: records, today: today)
        let stop = ScenarioChange(kind: .stop, from: Day(2027, 1, 1), entryKey: "salary")
        let then = Runway.calculate(startingBalance: 20000, entries: Scenario.apply(records, changes: [stop], id: id), today: today)
        #expect(then.zeroCashDate != nil)
        #expect((then.projectedCash(on: today.adding(months: 6)) ?? 0) < (now.projectedCash(on: today.adding(months: 6)) ?? 0))
    }

    @Test func changesAreSavedAndReadBack() throws {
        let change = ScenarioChange(kind: .share, from: Day(2027, 1, 1), entryKey: "salary", percent: 80)
        let data = try JSONEncoder().encode([change])
        #expect(try JSONDecoder().decode([ScenarioChange].self, from: data) == [change])
    }
}
