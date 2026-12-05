import Foundation
import Testing
@testable import KeystoneKit

@Suite("Assets")
struct AssetTests {
    @Test func oneValuePerDay() {
        var values: [(date: Day, value: Decimal)] = []
        values = AssetValues.setting(10_000, on: Day(2026, 1, 31), in: values)
        values = AssetValues.setting(11_000, on: Day(2026, 6, 30), in: values)
        values = AssetValues.setting(11_500, on: Day(2026, 6, 30), in: values)
        #expect(values.count == 2 && values.last?.value == 11_500)
        #expect(AssetValues.value(on: Day(2026, 3, 1), in: values) == 10_000)
        #expect(AssetValues.value(on: Day(2025, 12, 31), in: values) == nil)
    }

    @Test func changeSinceTheLastValue() {
        let values: [(date: Day, value: Decimal)] = [(Day(2026, 6, 30), 11_500), (Day(2026, 1, 31), 10_000)]
        #expect(AssetValues.change(values) == 1_500)
        #expect(AssetValues.change([(Day(2026, 1, 31), 10_000)]) == nil)
    }

    @Test func nudgeWhenOverAYearOld() {
        #expect(AssetValues.isStale(lastDate: Day(2025, 12, 4), today: Day(2026, 12, 5)))
        #expect(!AssetValues.isStale(lastDate: Day(2025, 12, 5), today: Day(2026, 12, 5)))
        #expect(!AssetValues.isStale(lastDate: nil, today: Day(2026, 12, 5)))
    }

    @Test func unitsStillToVestDontCountYet() {
        let lines: [(date: Day, units: Decimal)] = [(Day(2025, 3, 1), 40), (Day(2026, 3, 1), 10), (Day(2027, 3, 1), 10), (Day(2026, 9, 1), -5)]
        #expect(AssetUnits.units(on: Day(2026, 12, 5), lines: lines) == 45)
        #expect(AssetUnits.units(on: Day(2027, 3, 1), lines: lines) == 55)
    }
}

@Suite("Net worth")
struct NetWorthTests {
    @Test func cashPlusRetirementPlusAssetsMinusDebts() {
        let point = NetWorthPoint(date: Day(2026, 12, 5), cash: 12_400, retirement: 260_550, assets: 57_220, debts: 15_013)
        #expect(point.total == 315_157)
    }

    @Test func twentyFourMonthEndsEndingToday() {
        let days = NetWorth.days(today: Day(2026, 12, 5))
        #expect(days.count == 24)
        #expect(days.first == Day(2025, 1, 31) && days[days.count - 2] == Day(2026, 11, 30) && days.last == Day(2026, 12, 5))
    }

    @Test func eachPartIsTakenOnItsDay() {
        let debt = DebtPlan.build(DebtTerms(name: "Loan", balance: 1_000, start: Day(2026, 1, 1), monthlyPayment: 500, firstPayment: Day(2026, 2, 1)))
        let series = NetWorth.series([Day(2026, 1, 31), Day(2026, 2, 28), Day(2026, 3, 31)], cash: { _ in 5_000 },
                                     retirement: { RetirementSavings.total([(.pillar3a, [StatementFigure(date: Day(2026, 3, 1), balance: 2_000)])], on: $0) },
                                     assets: { _ in 0 }, debts: { debt.owed(on: $0) })
        #expect(series.map(\.total) == [4_000, 4_500, 7_000])
    }
}
