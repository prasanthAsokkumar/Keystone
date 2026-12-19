import Foundation
import Testing
@testable import KeystoneKit

@Suite("Debts")
struct DebtTests {
    @Test func monthlyPaymentsWithInterest() {
        // 1'200 at 12% a year (1% a month), 400 a month from 1 Feb.
        let plan = DebtPlan.build(DebtTerms(name: "Car loan", balance: 1_200, start: Day(2027, 1, 1), yearlyRate: 12,
                                            monthlyPayment: 400, firstPayment: Day(2027, 2, 1)))
        #expect(plan.steps.map(\.interest) == [12, Decimal(string: "8.12")!, Decimal(string: "4.20")!, Decimal(string: "0.24")!])
        #expect(plan.steps.map(\.payment).prefix(3) == [400, 400, 400])
        #expect(plan.steps.last?.payment == Decimal(string: "24.56")!)
        #expect(plan.paysOff && plan.payoffDate == Day(2027, 5, 1))
        #expect(plan.owed(on: Day(2027, 2, 15)) == 812)
        #expect(plan.nextPayment(after: Day(2027, 2, 1))?.date == Day(2027, 3, 1))
    }

    @Test func paidAllAtOnceWithCompoundInterest() {
        let plan = DebtPlan.build(DebtTerms(name: "Family", balance: 10_000, start: Day(2027, 1, 1), yearlyRate: 12,
                                            firstPayment: Day(2027, 4, 1)))
        // Three months at 1%: 10'000 × (1.01³ − 1) = 303.01.
        #expect(plan.steps.count == 1 && plan.steps[0].interest == Decimal(string: "303.01")!)
        #expect(plan.steps[0].payment == Decimal(string: "10303.01")!)
    }

    @Test func interestOnlyRunsUntilRepaid() {
        let plan = DebtPlan.build(DebtTerms(name: "Private", balance: 6_000, start: Day(2027, 1, 1), yearlyRate: 30,
                                            firstPayment: Day(2027, 2, 1), interestOnly: true))
        #expect(plan.isOpenEnded && !plan.paysOff)
        #expect(plan.steps[0].payment == 150 && plan.steps[0].interest == 150)
        #expect(plan.steps.count == DebtPlan.maxPayments)
    }

    @Test func paymentsCountInHowLongTheMoneyLasts() {
        let plan = DebtPlan.build(DebtTerms(name: "Car loan", balance: 1_200, start: Day(2027, 1, 1), monthlyPayment: 400,
                                            firstPayment: Day(2027, 2, 1)))
        let records = plan.records(firstID: 100, accountID: nil)
        #expect(records.count == 3 && records.allSatisfy { $0.isDebtPayment && $0.kind == .expense })
        let summary = Runway.calculate(startingBalance: 2_000, entries: records, today: Day(2027, 1, 15))
        #expect(summary.zeroCashDate == nil)
        let tight = Runway.calculate(startingBalance: 1_000, entries: records, today: Day(2027, 1, 15))
        #expect(tight.zeroCashDate == Day(2027, 4, 1) && tight.zeroCashCause == "Car loan payment")
    }

    @Test func anExtraPaymentShortensThePlan() {
        var terms = DebtTerms(name: "Car loan", balance: 1_200, start: Day(2027, 1, 1), monthlyPayment: 400, firstPayment: Day(2027, 2, 1))
        #expect(DebtPlan.build(terms).payoffDate == Day(2027, 4, 1))
        terms.extras = [(Day(2027, 2, 10), 400)]
        let plan = DebtPlan.build(terms)
        #expect(plan.payoffDate == Day(2027, 3, 1) && plan.steps.filter(\.isExtra).count == 1)
        #expect(plan.owed(on: Day(2027, 2, 10)) == 400)
    }

    @Test func aHiddenNameIsInNoPayment() {
        let plan = DebtPlan.build(DebtTerms(name: "Family", balance: 1_000, start: Day(2027, 1, 1), monthlyPayment: 500,
                                            firstPayment: Day(2027, 2, 1), extras: [(Day(2027, 1, 10), 100), (Day(2027, 1, 20), -200)]))
        let records = plan.records(firstID: 0, accountID: nil, name: "Debt 1")
        #expect(!records.isEmpty && records.allSatisfy { $0.description.hasPrefix("Debt 1 ") })
        #expect(records.map(\.amount) == plan.records(firstID: 0, accountID: nil).map(\.amount))
    }

    @Test func borrowingMoreGrowsTheDebtAndComesInAsIncomeThatIsNotEarnings() {
        let terms = DebtTerms(name: "Family", balance: 1_000, start: Day(2027, 1, 1), monthlyPayment: 500,
                              firstPayment: Day(2027, 2, 1), extras: [(Day(2027, 2, 15), -1_000)])
        let plan = DebtPlan.build(terms)
        #expect(terms.totalBorrowed == 2_000)
        #expect(plan.owed(on: Day(2027, 2, 15)) == 1_500 && plan.payoffDate == Day(2027, 5, 1))
        let borrowed = plan.records(firstID: 0, accountID: nil).filter(\.isBorrowing)
        #expect(borrowed.count == 1 && borrowed[0].amount == 1_000 && borrowed[0].kind == .income)
        // Money lasts counts the cash, but the year's income leaves borrowing out.
        let summary = Runway.calculate(startingBalance: 0, entries: plan.records(firstID: 0, accountID: nil), today: Day(2027, 1, 15))
        #expect(summary.yearAheadIncome == 0)
    }
}
