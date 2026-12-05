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
