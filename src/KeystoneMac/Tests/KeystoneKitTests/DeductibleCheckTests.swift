import Foundation
import Testing
@testable import KeystoneKit

@Suite("Which deductible is cheapest")
struct DeductibleCheckTests {
    private func compare(_ deductible: Decimal, costs: Decimal, premium: Decimal = 4_800, child: Bool = false) -> DeductibleCheck? {
        DeductibleCheck(deductible: deductible, yearlyPremium: premium, medicalCosts: costs, isChild: child)
    }

    @Test func discountsAreTheOfficialMaximum() {
        #expect([500, 1_000, 1_500, 2_000, 2_500].map { DeductibleCheck.discount($0, isChild: false) } == [140, 490, 840, 1_190, 1_540])
        #expect([100, 600].map { DeductibleCheck.discount($0, isChild: true) } == [70, 420])
    }

    @Test func healthyPeopleSaveWithTheHighest() throws {
        let check = try #require(compare(300, costs: 0))
        #expect(check.best.deductible == 2_500 && check.saving == 1_540 && check.shouldChange)
        #expect(check.best.premium == 3_260 && check.best.total == 3_260 && check.best.worstCase == 3_200)
    }

    @Test func highCostsSpeakForTheLowest() throws {
        let check = try #require(compare(2_500, costs: 5_000))
        // 300 + 470 against 2,500 + 250, less the discount of 1,540.
        #expect(check.best.deductible == 300 && check.saving == 440)
        #expect(check.current.difference == 0 && check.best.premium == 6_340)
    }

    @Test func theLineBetweenThemIsTheBreakEven() throws {
        let line = DeductibleCheck.breakEven(isChild: false)
        #expect(line > 2_011 && line < 2_012)
        #expect(compare(1_000, costs: line - 1)?.best.deductible == 2_500)
        #expect(compare(1_000, costs: line + 1)?.best.deductible == 300)
        let child = DeductibleCheck.breakEven(isChild: true)
        #expect(compare(0, costs: child - 1, child: true)?.best.deductible == 600)
        #expect(compare(0, costs: child + 1, child: true)?.best.deductible == 0)
    }

    @Test func smallDifferencesAreNotWorthAChange() throws {
        let check = try #require(compare(2_500, costs: 2_040))
        #expect(check.best.deductible == 300 && !check.shouldChange)
    }

    @Test func worksWithoutAPremiumButNotWithoutADeductible() {
        #expect(compare(300, costs: 0, premium: 0)?.best.premium == nil)
        #expect(compare(300, costs: 0, premium: 0)?.saving == 1_540)
        #expect(compare(750, costs: 0) == nil && compare(0, costs: 0) == nil)
    }

    @Test func findsTheCostsBehindCostSharing() {
        for costs: Decimal in [0, 400, 2_500, 6_000] {
            let sharing = DeductibleCheck.ownCosts(of: costs, deductible: 1_500, isChild: false)
            #expect(DeductibleCheck.medicalCosts(fromCostSharing: sharing, deductible: 1_500, isChild: false) == costs)
        }
        #expect(DeductibleCheck.medicalCosts(fromCostSharing: 5_000, deductible: 300, isChild: false) == 7_300)
    }

    @Test func knowsTheLastDayForAChange() {
        func change(_ from: Decimal, _ to: Decimal, _ today: Day) -> [Day] {
            let change = DeductibleCheck.change(from: from, to: to, today: today)
            return [change.starts, change.by]
        }
        #expect(change(2_500, 300, Day(2026, 11, 30)) == [Day(2027, 1, 1), Day(2026, 11, 30)])
        #expect(change(2_500, 300, Day(2026, 12, 19)) == [Day(2028, 1, 1), Day(2027, 11, 30)])
        #expect(change(300, 2_500, Day(2026, 12, 19)) == [Day(2027, 1, 1), Day(2026, 12, 31)])
    }

    @Test func comesUpInAutumn() {
        #expect(DeductibleCheck.season(today: Day(2027, 9, 30), raises: true) == nil)
        #expect(DeductibleCheck.season(today: Day(2027, 10, 1), raises: false) == 2028)
        #expect(DeductibleCheck.season(today: Day(2027, 12, 1), raises: false) == nil)
        #expect(DeductibleCheck.season(today: Day(2027, 12, 1), raises: true) == 2028)
    }
}
