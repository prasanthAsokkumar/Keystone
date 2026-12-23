import Foundation
import SwiftData
import KeystoneKit

/// The year's tax from the tariffs bundled with Keystone (S-077). Nothing here goes online.
extension AppModel {
    /// Where the household pays tax: chosen on Taxes, or the town in the address on letters.
    var taxCommune: TaxCommune? {
        settings.taxCommune > 0 ? TaxTariffs.shared.commune(settings.taxCommune) : TaxTariffs.shared.commune(inAddress: settings.letterAddress)
    }

    /// Members who are 18 or older at the end of the year; without a birth date someone counts as an adult.
    func taxAdults(_ year: Int) -> [Member] { members.filter { (age($0, endOf: year) ?? 18) >= 18 } }

    /// Ages of the children born by the end of the year.
    func taxChildAges(_ year: Int) -> [Int] { members.compactMap { age($0, endOf: year) }.filter { (0..<18).contains($0) } }

    private func age(_ member: Member, endOf year: Int) -> Int? { member.birthDate.map { year - $0.year } }

    func taxBreakdown(_ year: Int) -> TaxBreakdown? { taxCommune == nil ? nil : taxBreakdown(year, facts: taxYearReport(year).facts) }

    /// The tax with these figures: the year's own, or the year's with one thing changed.
    func taxBreakdown(_ year: Int, facts: TaxFacts) -> TaxBreakdown? {
        guard let commune = taxCommune else { return nil }
        guard facts.otherIncome > 0 || facts.salaries.contains(where: { $0.amount > 0 }) else { return nil }
        let adults = taxAdults(year), children = taxChildAges(year)
        let churches = adults.map { TaxChurch(rawValue: $0.taxChurch) ?? .none }
        func input(couple: Bool, salaries: [Double], children: [Int], share: Double, supports: Bool = true, churches: [TaxChurch]) -> TaxCase {
            var input = TaxCase(commune: commune.id, isCouple: couple, childAges: children, salaries: salaries,
                    otherIncome: facts.otherIncome.double * share, deductions: facts.deductions.double * share, childcare: facts.childcare.double * share,
                    premiums: facts.premiums.double * share, rent: facts.rent.double * share, wealth: facts.wealth.double * share, churches: churches)
            input.commuting = facts.commuting.double * share
            input.meals = facts.meals.double * share
            input.training = facts.training.double * share
            input.parties = facts.parties.double * share
            // A person in need counts on one return only.
            input.support = supports ? facts.inNeed.double : 0
            return input
        }
        guard adults.count > 1, settings.taxSeparately else {
            return TaxTariffs.shared.breakdown(input(couple: adults.count > 1, salaries: facts.salaries.map(\.amount.double), children: children, share: 1, churches: churches))
        }
        // Each adult's own salary; what isn't anyone's own is split equally, and the children go with the higher salary.
        var salaries = adults.map { adult in facts.salaries.filter { $0.member === adult }.reduce(0) { $0 + $1.amount.double } }
        salaries[0] += facts.salaries.filter { sum in !adults.contains { $0 === sum.member } }.reduce(0) { $0 + $1.amount.double }
        let first = salaries.indices.max { salaries[$0] < salaries[$1] }
        return salaries.indices.compactMap { index in
            TaxTariffs.shared.breakdown(input(couple: false, salaries: [salaries[index]], children: index == first ? children : [],
                                              share: 1 / Double(adults.count), supports: index == first, churches: [churches[index]]))
        }.reduce(TaxBreakdown(), +)
    }

    func setTaxCommune(_ commune: TaxCommune) {
        settings.taxCommune = commune.id
        save()
    }

    func setTaxSeparately(_ separately: Bool) {
        settings.taxSeparately = separately
        save()
    }

    func setTaxChurch(_ church: TaxChurch, for member: Member) {
        member.taxChurch = church.rawValue
        save()
    }
}
