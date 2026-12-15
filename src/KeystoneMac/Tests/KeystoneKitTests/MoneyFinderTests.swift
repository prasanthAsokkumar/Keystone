import Foundation
import Testing
@testable import KeystoneKit

struct MoneyFinderTests {
    let today = Day(2026, 12, 15)

    func monthly(_ text: String, _ amounts: [Decimal], category: String = "Subscriptions", planned: Bool = false) -> [Charge] {
        amounts.enumerated().map { i, amount in
            Charge(entry: i, text: text, category: category, amount: amount, date: Day(2026, 12, 5).adding(months: i - amounts.count + 1),
                   isPlanned: planned)
        }
    }

    @Test func payeeIgnoresNumbersAndCompanyForms() {
        #expect(MoneyFinder.payee("NETFLIX.COM 8841") == MoneyFinder.payee("Netflix com"))
        #expect(MoneyFinder.payee("Swisscom (Schweiz) AG") == "swisscom")
        #expect(MoneyFinder.payee("12.11.2026") == "")
    }

    @Test func aLastingPriceRiseIsFound() {
        let rises = MoneyFinder.priceRises(monthly("Netflix", [17.9, 17.9, 17.9, 20.9, 20.9]), today: today)
        #expect(rises.count == 1)
        #expect(rises.first?.yearly == 36)
        #expect(rises.first?.since == Day(2026, 11, 5))
    }

    @Test func whatVariesIsNoPriceRise() {
        #expect(MoneyFinder.priceRises(monthly("Power", [80, 95, 70, 110, 110]), today: today).isEmpty)
        // One higher month may be a one-off.
        #expect(MoneyFinder.priceRises(monthly("Phone", [60, 60, 60, 75]), today: today).isEmpty)
        #expect(MoneyFinder.priceRises(monthly("Coop", [100, 100, 120, 120], category: "Groceries"), today: today).isEmpty)
        #expect(MoneyFinder.priceRises(monthly("Gym", [89, 89, 89, 89]), today: today).isEmpty)
        // Ended in summer: nothing left to save.
        let old = monthly("Old", [10, 10, 12, 12]).map { c in var c = c; c.date = c.date.adding(months: -5); return c }
        #expect(MoneyFinder.priceRises(old, today: today).isEmpty)
    }

    @Test func aYearlyPriceRiseNeedsTwoTimes() {
        let charges = [Charge(entry: 0, text: "Car insurance", amount: 1100, date: Day(2025, 6, 1)),
                       Charge(entry: 1, text: "Car insurance", amount: 1180, date: Day(2026, 6, 1))]
        #expect(MoneyFinder.priceRises(charges, today: today).first?.yearly == 80)
    }

    @Test func aForgottenSubscriptionIsFoundUnlessKnown() {
        let charges = monthly("SPOTIFY P1A2B3", [13.95, 13.95, 13.95])
        #expect(MoneyFinder.unplannedRegular(charges, known: ["Swisscom"], today: today).count == 1)
        #expect(MoneyFinder.unplannedRegular(charges, known: ["Spotify AB"], today: today).isEmpty)
        #expect(MoneyFinder.unplannedRegular(monthly("Spotify", [13.95, 13.95, 13.95], planned: true), known: [], today: today).isEmpty)
        #expect(MoneyFinder.unplannedRegular(monthly("Spotify", [13.95, 13.95]), known: [], today: today).isEmpty)
        #expect(MoneyFinder.unplannedRegular(monthly("Restaurant", [40, 85, 60]), known: [], today: today).isEmpty)
    }

    @Test func twoBankBookingsOfTheSameAmountAreADoubleCharge() {
        func charge(_ id: Int, _ amount: Decimal, _ day: Int, _ reference: String) -> Charge {
            Charge(entry: id, text: "Digitec Galaxus", amount: amount, date: Day(2026, 12, day), bankReference: reference)
        }
        #expect(MoneyFinder.chargedTwice([charge(0, 149, 1, "a"), charge(1, 149, 2, "b")], today: today).count == 1)
        // Entered by hand and imported: one payment, so not the shop's mistake.
        #expect(MoneyFinder.chargedTwice([charge(0, 149, 1, ""), charge(1, 149, 2, "b")], today: today).isEmpty)
        #expect(MoneyFinder.chargedTwice([charge(0, 149, 1, "a"), charge(1, 149, 9, "b")], today: today).isEmpty)
        #expect(MoneyFinder.chargedTwice([charge(0, 4.5, 1, "a"), charge(1, 4.5, 1, "b")], today: today).isEmpty)
    }

    @Test func doubleCoverFindsTheSuperfluousPolicy() {
        let combined = CoverFacts(kind: .householdLiability, member: nil, yearlyPremium: 410)
        let own = CoverFacts(kind: .privateLiability, member: 0, yearlyPremium: 120)
        let pairs = MoneyFinder.doubleCover([combined, own])
        #expect(pairs.count == 1 && pairs[0].extra == 1 && pairs[0].other == 0)
        #expect(MoneyFinder.doubleCover([CoverFacts(kind: .car, member: nil, yearlyPremium: 900),
                                         CoverFacts(kind: .car, member: nil, yearlyPremium: 800)]).isEmpty)
        #expect(MoneyFinder.doubleCover([CoverFacts(kind: .healthBasic, member: 0, yearlyPremium: 4000),
                                         CoverFacts(kind: .healthBasic, member: 1, yearlyPremium: 4000)]).isEmpty)
        #expect(MoneyFinder.doubleCover([CoverFacts(kind: .householdContents, member: nil, yearlyPremium: 200), own]).isEmpty)
    }

    @Test func missedDeductionsNeedTheWholeWord() {
        #expect(MoneyFinder.missedDeduction(text: "Spende UNICEF Schweiz", category: "Other") == "Donations")
        #expect(MoneyFinder.missedDeduction(text: "Pro Juventute", category: "") == "Donations")
        #expect(MoneyFinder.missedDeduction(text: "Kita Sonnenschein", category: "Bills") == "Childcare")
        #expect(MoneyFinder.missedDeduction(text: "MacBook Pro", category: "Other") == nil)
        #expect(MoneyFinder.missedDeduction(text: "Spende", category: "Donations") == nil)
        #expect(MoneyFinder.missedDeduction(text: "Aspendenz", category: "Other") == nil)
    }

    @Test func aRepairCountsWhileCovered() {
        func found(_ text: String, _ date: Day) -> Bool {
            MoneyFinder.isRepair(text: text, date: date, of: "Washing machine", purchased: Day(2025, 1, 10), months: 24)
        }
        #expect(found("Washing machine repair", Day(2026, 8, 3)))
        #expect(!found("Washing machine repair", Day(2027, 1, 11)))
        #expect(!found("Washing machine", Day(2026, 8, 3)))
        #expect(!found("Car repair", Day(2026, 8, 3)))
    }

    @Test func costsAfterTheEndAreFound() {
        func found(end: Day?, renews: Bool, cost: Day?) -> Bool {
            MoneyFinder.paidAfterEnd(termEnd: end, renews: renews, costEnd: cost, recurrence: .monthly, today: today)
        }
        #expect(found(end: Day(2026, 9, 30), renews: false, cost: nil))
        #expect(!found(end: Day(2026, 9, 30), renews: true, cost: nil))
        #expect(!found(end: Day(2026, 9, 30), renews: false, cost: Day(2026, 9, 30)))
        #expect(!found(end: Day(2027, 9, 30), renews: false, cost: nil))
    }
}
