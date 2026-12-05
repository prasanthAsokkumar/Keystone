import Foundation
import Testing
@testable import KeystoneKit

@Suite("Retirement savings")
struct RetirementTests {
    let fund = [StatementFigure(date: Day(2025, 1, 1), balance: 80_000), StatementFigure(date: Day(2026, 1, 1), balance: 91_500)]
    let pillar3a = [StatementFigure(date: Day(2025, 12, 31), balance: 24_300)]
    let ahv = [StatementFigure(date: Day(2026, 1, 1), balance: 0)]

    @Test func totalTheLatestStatementOfEachAccount() {
        let accounts: [(pillar: PensionPillar, statements: [StatementFigure])] = [(.pensionFund, fund), (.pillar3a, pillar3a), (.ahv, ahv)]
        #expect(RetirementSavings.total(accounts, on: Day(2026, 12, 5)) == 115_800)
        // Before the 2026 letter the fund counts with its 2025 balance; the 3a account had none yet.
        #expect(RetirementSavings.total(accounts, on: Day(2025, 6, 1)) == 80_000)
    }

    @Test func ahvHasNoSavings() {
        #expect(!PensionPillar.ahv.hasSavings && PensionPillar.vestedBenefits.hasSavings)
    }
}

@Suite("Pillar 3a")
struct Pillar3aTests {
    @Test func limitsWithAndWithoutPensionFund() {
        #expect(SwissPension.pillar3aLimit(year: 2026, hasPensionFund: true) == 7_258)
        #expect(SwissPension.pillar3aLimit(year: 2026, hasPensionFund: false) == 36_288)
        #expect(SwissPension.pillar3aLimit(year: 2023, hasPensionFund: true) == 7_056)
        // The latest known year is reused for later years, and the first for earlier ones.
        #expect(SwissPension.pillar3aLimit(year: 2031, hasPensionFund: true) == 7_258)
        #expect(SwissPension.pillar3aLimit(year: 2010, hasPensionFund: true) == 6_883)
    }

    @Test func monthEndSuggestionInWholeFiftiesUpToTheRoomLeft() {
        #expect(SwissPension.monthEndPillar3a(leftThisMonth: 1_234, roomLeft: 5_000) == 1_200)
        #expect(SwissPension.monthEndPillar3a(leftThisMonth: 1_234, roomLeft: 658) == 658)
        #expect(SwissPension.monthEndPillar3a(leftThisMonth: 49, roomLeft: 5_000) == 0)
        #expect(SwissPension.monthEndPillar3a(leftThisMonth: 800, roomLeft: 0) == 0)
    }

    @Test func onlyInAMonthsLastSevenDaysAndNotInDecember() {
        #expect(SwissPension.isMonthEndWindow(Day(2027, 1, 25)))
        #expect(!SwissPension.isMonthEndWindow(Day(2027, 1, 24)))
        #expect(SwissPension.isMonthEndWindow(Day(2027, 2, 22)))
        #expect(!SwissPension.isMonthEndWindow(Day(2026, 12, 28)))
    }

    @Test func leftOverLeavesTransfersAndBorrowingOut() {
        let entries = [
            EntryRecord(id: 1, amount: 7_000, kind: .income, recurrence: .monthly, date: Day(2027, 1, 25)),
            EntryRecord(id: 2, amount: 5_200, kind: .expense, recurrence: .monthly, date: Day(2027, 1, 1)),
            EntryRecord(id: 3, amount: 800, kind: .transfer, recurrence: .monthly, date: Day(2027, 1, 26), accountID: 1, toAccountID: 2),
            EntryRecord(id: 4, amount: 2_000, kind: .income, date: Day(2027, 3, 10), isDebtPayment: true),
        ]
        #expect(SwissPension.monthLeftOver(entries, today: Day(2027, 3, 27)) == 1_800)
    }
}
