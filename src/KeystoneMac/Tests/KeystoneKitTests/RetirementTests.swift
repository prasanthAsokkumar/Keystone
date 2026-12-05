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
