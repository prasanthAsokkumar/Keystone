import Foundation
import Testing
@testable import KeystoneKit

@Suite("Tax year")
struct TaxTests {
    @Test func pillar3aIsCappedAtTheLimit() {
        #expect(TaxRules.pillar3aDeductible(paid: 8_000, limit: 7_258) == 7_258)
        #expect(TaxRules.pillar3aDeductible(paid: 600, limit: 7_258) == 600)
    }

    @Test func medicalCostsCountOnlyAboveFivePercent() {
        #expect(TaxRules.medicalDeductible(costs: 6_000, netIncome: 100_000) == 1_000)
        #expect(TaxRules.medicalDeductible(costs: 340, netIncome: 100_000) == 0)
        #expect(TaxRules.medicalThreshold(netIncome: 80_000) == 4_000)
    }

    @Test func debtInterestPerYear() {
        let plan = DebtPlan.build(DebtTerms(name: "Car", balance: 12_000, start: Day(2026, 1, 1), yearlyRate: 6, monthlyPayment: 1_000, firstPayment: Day(2026, 2, 1)))
        let total = plan.steps.reduce(Decimal(0)) { $0 + $1.interest }
        #expect(plan.interest(inYear: 2026) + plan.interest(inYear: 2027) == total)
        #expect(plan.interest(inYear: 2026) > 0)
    }

    @Test func checklistTicksAMatchingCertificate() {
        let papers = [
            TaxPaper(id: 1, date: Day(2027, 1, 20), words: "Lohnausweis 2026 Rheinwerk AG", memberID: 7, kind: .payslip),
            TaxPaper(id: 2, date: Day(2026, 3, 1), words: "Lohnausweis 2025", memberID: 8, kind: .payslip),
            TaxPaper(id: 3, date: Day(2027, 2, 2), words: "Steuerauszug Sparkonto", memberID: nil, kind: .statement),
        ]
        #expect(TaxPapers.find(papers, year: 2026, words: TaxPapers.salaryWords) { $0.memberID == 7 }?.id == 1)
        // Last year's certificate is outside 2026's window.
        #expect(TaxPapers.find(papers, year: 2026, words: TaxPapers.salaryWords) { $0.memberID == 8 } == nil)
        #expect(TaxPapers.find(papers, year: 2026, words: TaxPapers.bankWords) { $0.kind == .statement }?.id == 3)
        #expect(TaxPapers.find(papers, year: 2026, words: TaxPapers.premiumWords) == nil)
    }
}

@Suite("Tax estimate")
struct TaxEstimateTests {
    let taxable: (Int) -> Decimal = { [2025: 100_000, 2026: 120_000][$0] ?? 0 }

    @Test func rateFromLastYearAppliedToThisYear() {
        let estimate = TaxEstimate.make(year: 2026, assessments: [2025: 15_000], handRate: nil, paid: 12_000, taxable: taxable)
        #expect(estimate?.source == .pastYear(2025, rate: 0.15))
        #expect(estimate?.total == 18_000)
        #expect(estimate?.balance == 6_000 && estimate?.isAboutRight == false)
    }

    @Test func thisYearsAssessmentWins() {
        let estimate = TaxEstimate.make(year: 2026, assessments: [2025: 15_000, 2026: 17_500], handRate: 10, paid: 17_400, taxable: taxable)
        #expect(estimate?.source == .assessed && estimate?.total == 17_500 && estimate?.isAboutRight == true)
    }

    @Test func tariffsWinOverARateButNotOverTheAssessment() {
        let tariff = (total: Decimal(string: "16200.4")!, year: 2026)
        let estimate = TaxEstimate.make(year: 2026, assessments: [2025: 15_000], handRate: 10, tariff: tariff, paid: 16_200, taxable: taxable)
        #expect(estimate?.source == .tariffs(2026) && estimate?.total == 16_200 && estimate?.isAboutRight == true)
        #expect(TaxEstimate.make(year: 2026, assessments: [2026: 17_500], handRate: nil, tariff: tariff, paid: 0, taxable: taxable)?.source == .assessed)
    }

    @Test func handRateWithoutAPastYear() {
        let estimate = TaxEstimate.make(year: 2026, assessments: [:], handRate: 12.5, paid: 16_000, taxable: taxable)
        #expect(estimate?.total == 15_000 && estimate?.balance == -1_000)
        // A tax entered for a year without income can't give a rate.
        #expect(TaxEstimate.make(year: 2026, assessments: [2024: 9_000], handRate: nil, paid: 0, taxable: taxable) == nil)
    }
}
