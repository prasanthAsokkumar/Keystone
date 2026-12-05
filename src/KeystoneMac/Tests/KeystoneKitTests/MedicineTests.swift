import Foundation
import Testing
@testable import KeystoneKit

@Suite("Medicines")
struct MedicineTests {
    @Test func runsOutOnCountedDayPlusStockOverDailyDose() {
        // 1 tablet morning and evening, 20 on hand on 1 Dec: 10 full days, the last on 10 Dec.
        let supply = MedicineSupply(dose: 1, morning: true, evening: true, stock: 20, countedOn: Day(2026, 12, 1))
        #expect(supply.perDay == 2)
        #expect(supply.runsOutOn == Day(2026, 12, 10))
        #expect(supply.stock(on: Day(2026, 12, 5)) == 12)
        #expect(supply.stock(on: Day(2027, 1, 5)) == 0)
    }

    @Test func halfDoses() {
        let supply = MedicineSupply(dose: 0.5, morning: true, stock: 15, countedOn: Day(2026, 12, 1))
        #expect(supply.runsOutOn == Day(2026, 12, 30))
    }

    @Test func asNeededHasNoDate() {
        let supply = MedicineSupply(dose: 1, morning: true, asNeeded: true, stock: 20, countedOn: Day(2026, 12, 1))
        #expect(supply.perDay == 0 && supply.runsOutOn == nil)
        #expect(MedicineSupply(dose: 1, morning: true).runsOutOn == nil)
    }

    @Test func refillAddsAPackToWhatIsLeft() {
        let supply = MedicineSupply(dose: 1, morning: true, stock: 10, countedOn: Day(2026, 12, 1))
        let refilled = supply.refilled(packSize: 30, today: Day(2026, 12, 5))
        #expect(refilled.stock == 36 && refilled.countedOn == Day(2026, 12, 5))
        #expect(refilled.runsOutOn == Day(2027, 1, 9))
    }
}
