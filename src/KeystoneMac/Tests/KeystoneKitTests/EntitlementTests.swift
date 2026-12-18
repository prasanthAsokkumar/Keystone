import Foundation
import Testing
@testable import KeystoneKit

@Suite("Money you may be entitled to")
struct EntitlementTests {
    let today = Day(2026, 12, 19)

    @Test func fitsByAge() {
        let born: [Day?] = [Day(1986, 4, 12), Day(2019, 2, 20), Day(2010, 12, 19), Day(2026, 8, 1), Day(1958, 1, 1), nil]
        #expect(Entitlement.familyAllowance.fits(birthDates: born, today: today) == [1, 3])
        #expect(Entitlement.trainingAllowance.fits(birthDates: born, today: today) == [2])
        #expect(Entitlement.parentLeave.fits(birthDates: born, today: today) == [3])
        #expect(Entitlement.ahvGaps.fits(birthDates: born, today: today) == [0, 5])
        #expect(Entitlement.supplementaryBenefits.fits(birthDates: born, today: today) == [4])
        #expect(Entitlement.premiumReduction.fits(birthDates: [], today: today) == nil)
    }

    @Test func comesBackWhenItIsTimeToCheckAgain() {
        var lines = EntitlementLog.set(.premiumReduction, on: today, in: [])
        #expect(EntitlementLog.state(of: .premiumReduction, in: lines, today: today) == .checked(again: Day(2027, 12, 19)))
        #expect(EntitlementLog.state(of: .premiumReduction, in: lines, today: Day(2027, 12, 19)) == .open)
        lines = EntitlementLog.set(.lostPension, on: today, in: lines)
        #expect(EntitlementLog.state(of: .lostPension, in: lines, today: Day(2040, 1, 1)) == .checked(again: nil))
        lines = EntitlementLog.set(.premiumReduction, on: nil, in: lines)
        #expect(EntitlementLog.state(of: .premiumReduction, in: lines, today: today) == .notForUs && lines.count == 2)
        #expect(EntitlementLog.state(of: .premiumReduction, in: EntitlementLog.clear(.premiumReduction, in: lines), today: today) == .open)
    }
}
