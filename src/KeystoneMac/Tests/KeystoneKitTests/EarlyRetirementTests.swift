import Foundation
import Testing
@testable import KeystoneKit

@Suite("Retire early")
struct EarlyRetirementTests {
    let today = Day(2026, 1, 1)

    private func input(free: Decimal = 0, saving: Decimal = 5_000, locked: [EarlyRetirement.Locked] = [], spending: Decimal = 3_000,
                       yearlyReturn: Double = 0, withdrawal: Double = 4) -> EarlyRetirement.Input {
        EarlyRetirement.Input(today: today, free: free, freePerMonth: saving, locked: locked, spendingPerMonth: spending,
                              yearlyReturn: yearlyReturn, withdrawal: withdrawal)
    }

    @Test func theTargetIsYearlySpendingOverTheShareTakenOut() {
        #expect(EarlyRetirement.plan(input()).target == 900_000)
        #expect(EarlyRetirement.plan(input(withdrawal: 3)).target == 1_200_000)
    }

    @Test func withoutReturnsItIsPlainSaving() {
        // 900'000 at 5'000 a month: 180 months.
        #expect(EarlyRetirement.plan(input()).date == Day(2041, 1, 1))
        #expect(EarlyRetirement.plan(input(free: 900_000, saving: 0)).date == today)
    }

    @Test func returnsCompoundYearly() {
        let result = EarlyRetirement.plan(input(free: 100_000, saving: 0, yearlyReturn: 5))
        #expect(abs(result.points[12].total.double - 105_000) < 1)
        #expect(abs(result.points[120].total.double - 162_889.46) < 1)
    }

    @Test func lockedMoneyCountsButCantPayTheYearsBefore60() {
        // Enough in total today, but only a year's spending can be touched and the rest opens in ten years.
        let pot = EarlyRetirement.Locked(opens: Day(2036, 1, 1), balance: 900_000)
        let result = EarlyRetirement.plan(input(free: 36_000, saving: 1_000, locked: [pot]))
        #expect(result.targetDate == today)
        #expect(result.waitsForPensions)
        // After m months there is 36'000 + 1'000 m, which must pay 3'000 for the 120 − m months left: m = 81.
        #expect(result.date == Day(2032, 10, 1))
    }

    @Test func ahvPaysPartFrom65() {
        // 2'000 of 3'000 a month from 2036: 1'000 a month for good is 300'000, and 120 months of 2'000 until then.
        var plain = input(free: 540_000, saving: 0)
        plain.pensions = [EarlyRetirement.Pension(starts: Day(2036, 1, 1), perMonth: 2_000)]
        let result = EarlyRetirement.plan(plain)
        #expect(result.target == 540_000 && result.date == today)
        #expect(result.points[60].needed == 420_000 && result.points[120].needed == 300_000 && result.points[200].needed == 300_000)
        // With AHV far away the savings never need to be more than without it.
        plain.pensions[0].starts = Day(2076, 1, 1)
        #expect(EarlyRetirement.plan(plain).points[0].needed == 900_000)
    }

    @Test func openedPensionsAreFree() {
        let pot = EarlyRetirement.Locked(opens: Day(2025, 6, 1), balance: 900_000)
        let result = EarlyRetirement.plan(input(saving: 0, locked: [pot]))
        #expect(result.date == today && !result.waitsForPensions)
        #expect(result.free == 900_000 && result.locked == 0)
    }

    @Test func noDateWhenMoneyShrinksOrNothingIsSpent() {
        #expect(EarlyRetirement.plan(input(free: 50_000, saving: -500, yearlyReturn: 3)).date == nil)
        #expect(EarlyRetirement.plan(input(spending: 0)).date == nil)
    }

    @Test func spendingLessCountsTwice() {
        let plain = input()
        let less = EarlyRetirement.plan(plain.trying(.init(spendLess: 500), spendPercent: 100))
        let more = EarlyRetirement.plan(plain.trying(.init(earnMore: 500), spendPercent: 100))
        #expect(less.target == 750_000 && more.target == 900_000)
        #expect(less.date! < more.date! && more.date! < EarlyRetirement.plan(plain).date!)
    }

    @Test func whatTheGoalNeeds() {
        #expect(EarlyRetirement.savingNeeded(input(), by: Day(2041, 1, 1)) == 0)
        // 900'000 in 120 months: 7'500 a month, 2'500 more.
        #expect(EarlyRetirement.savingNeeded(input(), by: Day(2036, 1, 1)) == 2_500)
        #expect(EarlyRetirement.savingNeeded(input(), by: today) == nil)
    }

    @Test func aMortgageRunsLongACarLoanDoesNot() {
        let mortgage = DebtPlan.build(DebtTerms(name: "", balance: 400_000, start: today, yearlyRate: 3, monthlyPayment: 0,
                                                firstPayment: Day(2026, 2, 1), interestOnly: true, extras: []))
        let car = DebtPlan.build(DebtTerms(name: "", balance: 12_000, start: today, yearlyRate: 0, monthlyPayment: 500,
                                           firstPayment: Day(2026, 2, 1), interestOnly: false, extras: []))
        #expect(mortgage.isLongRunning && !car.isLongRunning)
        #expect(mortgage.paid(after: today, upTo: Day(2027, 1, 1)) == 12_000)
    }

    @Test func monthsSavedCount3aAsSavingAndLeaveOutTransfers() {
        let now = Day(2026, 4, 15)
        func entry(_ id: Int, _ amount: Decimal, _ kind: EntryKind, _ category: String = "") -> EntryRecord {
            EntryRecord(id: id, description: "", category: category, amount: amount, kind: kind, recurrence: .monthly, date: Day(2026, 1, 10))
        }
        let months = EarlyRetirement.monthsSaved([entry(1, 8_000, .income), entry(2, 5_000, .expense),
                                                  entry(3, 600, .expense, SwissPension.pillar3aCategory), entry(4, 900, .transfer)], today: now)
        // January to March: earlier months are empty, April isn't over.
        #expect(months.map(\.start.month) == [1, 2, 3])
        #expect(months.allSatisfy { $0.saved == 3_000 && $0.rate == 0.375 })
        #expect(EarlyRetirement.rate(months) == 0.375)
        #expect(EarlyRetirement.rate([]) == nil)
    }
}
