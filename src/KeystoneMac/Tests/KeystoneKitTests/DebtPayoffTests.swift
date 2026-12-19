import Foundation
import Testing
@testable import KeystoneKit

@Suite("Ways to pay off debts")
struct DebtPayoffTests {
    let today = Day(2026, 12, 19)

    private func monthly(_ name: String, _ balance: Decimal, rate: Decimal, _ payment: Decimal, first: Day = Day(2027, 1, 5)) -> DebtTerms {
        DebtTerms(name: name, balance: balance, start: Day(2026, 12, 1), yearlyRate: rate, monthlyPayment: payment, firstPayment: first)
    }

    /// A card, a car loan, a family loan due at once, a mortgage with some repayment, and a loan with more still to come.
    private var mixed: [DebtTerms] {
        [monthly("Card", 4_000, rate: 11, 150),
         monthly("Car", 14_800, rate: 3.9, 420, first: Day(2026, 3, 31)),
         DebtTerms(name: "Family", balance: 5_000, start: Day(2026, 9, 10), yearlyRate: 2, firstPayment: Day(2028, 9, 10)),
         DebtTerms(name: "Home", balance: 60_000, start: Day(2026, 6, 1), yearlyRate: 1.5, monthlyPayment: 500, firstPayment: Day(2026, 7, 1), interestOnly: true),
         DebtTerms(name: "Later", balance: 3_000, start: Day(2026, 11, 1), yearlyRate: 5, monthlyPayment: 200, firstPayment: Day(2026, 12, 15),
                   extras: [(Day(2027, 3, 10), 500), (Day(2027, 5, 2), -1_000)])]
    }

    @Test func asPlannedAgreesWithEachDebtsOwnPlan() {
        for terms in mixed {
            let plan = DebtPlan.build(terms)
            let payoff = DebtPayoff.run([terms], method: .asPlanned, today: today)
            #expect(payoff.freeOn == plan.payoffDate, "\(terms.name)")
            #expect(abs(payoff.interest - plan.interest(after: today)) < 1, "\(terms.name): \(payoff.interest) \(plan.interest(after: today))")
        }
    }

    @Test func extraMoneyAgreesWithExtraPaymentsInThePlan() {
        var terms = monthly("Car", 14_800, rate: 3.9, 420)
        let payoff = DebtPayoff.run([terms], method: .highestInterest, extra: 300, once: 1_000, today: today)
        terms.extras = [(today, 1_000)] + (1...60).map { (Day(2026, 12, 1).adding(months: $0), 300) }
        let plan = DebtPlan.build(terms)
        #expect(payoff.freeOn == plan.payoffDate)
        #expect(abs(payoff.interest - plan.interest(after: today)) < 1)
    }

    @Test func highestInterestCostsTheLeastAndSmallestEndsOneFirst() {
        let debts = [monthly("Big and dear", 12_000, rate: 10, 250), monthly("Small and cheap", 2_000, rate: 1, 50), monthly("Middle", 6_000, rate: 4, 120)]
        let all = PayoffComparison(debts, extra: 300, once: 0, today: today)
        #expect(all.highestInterest.interest < all.smallestFirst.interest)
        #expect(all.smallestFirst.interest < all.asPlanned.interest)
        #expect(all.suggested.method == .highestInterest)
        #expect(all.smallestFirst.paidOff[1]! < all.highestInterest.paidOff[1]!)
        #expect(all.suggested.freeOn! < all.asPlanned.freeOn!)
        #expect(all.withMore.freeOn! < all.suggested.freeOn! && all.withMore.interest < all.suggested.interest)
    }

    @Test func aPaidOffDebtPassesItsPaymentOn() {
        let debts = [monthly("Short", 600, rate: 0, 200), monthly("Long", 4_800, rate: 0, 200)]
        let planned = DebtPayoff.run(debts, method: .asPlanned, today: today)
        let passing = DebtPayoff.run(debts, method: .smallestFirst, today: today)
        #expect(planned.freeOn == Day(2028, 12, 5))
        // 3 months of 200 each, then 400 a month for the 4,200 left.
        #expect(passing.freeOn == Day(2028, 2, 1))
    }

    @Test func withoutInterestTheSmallestComesFirst() {
        let debts = [monthly("A", 5_000, rate: 0, 100), monthly("B", 1_000, rate: 0, 100)]
        #expect(PayoffComparison(debts, extra: 100, once: 0, today: today).suggested.method == .smallestFirst)
    }

    @Test func withNothingExtraItStillSuggestsTheDearestDebt() {
        // The dear loan and one without interest due at once: nothing to move yet, but extra money belongs on the dear one.
        let debts = [monthly("Car", 10_000, rate: 3.9, 420), DebtTerms(name: "Family", balance: 5_000, start: Day(2026, 9, 1), firstPayment: Day(2027, 8, 1))]
        let all = PayoffComparison(debts, extra: 0, once: 0, today: today)
        #expect(all.suggested.freeOn == all.asPlanned.freeOn)
        #expect(all.suggested.method == .highestInterest && all.suggested.order == [0, 1])
        #expect(all.withMore.method == .highestInterest && all.withMore.interest < all.suggested.interest)
    }

    @Test func debtsWithoutAnEndGetOneWithExtraMoney() {
        let home = DebtTerms(name: "Home", balance: 20_000, start: Day(2026, 1, 1), yearlyRate: 2, firstPayment: Day(2026, 2, 1), interestOnly: true)
        let card = monthly("Card", 5_000, rate: 12, 40)
        let stuck = PayoffComparison([home, card], extra: 0, once: 0, today: today)
        #expect(stuck.asPlanned.freeOn == nil && stuck.suggested.freeOn == nil)
        let moving = PayoffComparison([home, card], extra: 500, once: 0, today: today)
        #expect(moving.suggested.freeOn != nil && moving.suggested.order == [1, 0])
    }

    @Test func enoughMoneyTodayEndsItToday() {
        let payoff = DebtPayoff.run([monthly("A", 900, rate: 5, 100), monthly("B", 100, rate: 1, 10)], method: .highestInterest, once: 1_000, today: today)
        #expect(payoff.freeOn == today && payoff.interest == 0)
    }

    @Test func countsStartedMonths() {
        #expect(PayoffComparison.months(until: Day(2027, 1, 5), today: today) == 1)
        #expect(PayoffComparison.months(until: Day(2027, 12, 20), today: today) == 13)
        #expect(PayoffComparison.months(until: today, today: today) == 0)
    }
}
