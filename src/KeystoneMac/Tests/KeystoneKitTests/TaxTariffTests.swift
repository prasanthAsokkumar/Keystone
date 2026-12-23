import Foundation
import Testing
@testable import KeystoneKit

/// Compares with results of the federal tax administration's calculator for 2026, for made-up people.
@Suite("Tax tariffs")
struct TaxTariffTests {
    struct Reference: Decodable {
        let id: Int, canton: String, couple: Bool, children: [Int], wealth: Double, church: Int, net: [Double]
        let federal, cantonal, commune, churchTax, personal, total: Double
        let second: Bool

        var input: TaxCase {
            let church: TaxChurch = [1: .protestant, 2: .roman, 3: .christian][church] ?? .none
            // The calculator assumes these premiums, and a rent of a quarter of the income.
            return TaxCase(commune: id, isCouple: couple, childAges: children, salaries: net,
                           premiums: (couple ? 9_120 : 4_560) + 1_200 * Double(children.count), rent: net.reduce(0, +) / 4, wealth: wealth,
                           churches: [church, church])
        }
    }

    static func references() throws -> [Reference] {
        let url = try #require(Bundle.module.url(forResource: "tax-2026", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode([Reference].self, from: Data(contentsOf: url))
    }

    /// Families with little income, and in Vaud everyone, get reliefs Keystone doesn't know: there it may say too much.
    static func hasRelief(_ r: Reference) -> Bool {
        let net = r.net.reduce(0, +)
        return !r.children.isEmpty && net < 75_000 || r.canton == "VD" && net < 60_000
    }

    @Test func matchesTheFederalCalculatorInEveryCanton() throws {
        let references = try Self.references().filter { !Self.hasRelief($0) }
        #expect(Set(references.map(\.canton)).count == 26 && references.count > 250)
        for r in references {
            let tax = try #require(TaxTariffs.shared.breakdown(r.input))
            // Valais communes index their own brackets; a couple of percent elsewhere.
            let share = r.canton == "VS" ? 0.04 : 0.03
            #expect(abs(tax.total - r.total) <= max(150, r.total * share), "\(r.canton) \(r.id): \(Int(tax.total)), not \(Int(r.total))")
            #expect(abs(tax.federal - r.federal) <= 2, "\(r.canton) \(r.id)")
            #expect(abs(tax.church - r.churchTax) <= max(60, r.churchTax * 0.05), "\(r.canton) \(r.id) church: \(Int(tax.church)), not \(Int(r.churchTax))")
        }
        let close = try references.filter { abs(TaxTariffs.shared.breakdown($0.input)!.total - $0.total) <= max(30, $0.total * 0.01) }.count
        #expect(Double(close) >= Double(references.count) * 0.93, "\(close) of \(references.count) within 1%")
    }

    @Test func neverTooLittleForFamiliesWithReliefs() throws {
        for r in try Self.references() where Self.hasRelief(r) {
            let tax = try #require(TaxTariffs.shared.breakdown(r.input))
            #expect(tax.total >= r.total - 150, "\(r.canton): \(Int(tax.total)), not \(Int(r.total))")
        }
    }

    @Test func deductionsAndCouplesLowerTheTax() throws {
        func total(_ change: (inout TaxCase) -> Void = { _ in }) -> Double {
            var input = TaxCase(commune: 2701, salaries: [90_000], premiums: 5_000)
            change(&input)
            return TaxTariffs.shared.breakdown(input)!.total
        }
        #expect(total { $0.deductions = 7_000 } < total())
        #expect(total { $0.isCouple = true } < total())
        #expect(total { $0.isCouple = true; $0.childAges = [8] } < total { $0.isCouple = true })
        #expect(total { $0.wealth = 500_000 } > total())
        #expect(total { $0.churches = [.roman] } > total())
        #expect(total { $0.salaries = [] } == 0)
    }

    @Test func commutingAndMealsUpToTheirCaps() {
        func total(_ commune: Int, commuting: Double = 0, meals: Double = 0) -> Double {
            var input = TaxCase(commune: commune, salaries: [90_000], premiums: 5_000)
            input.commuting = commuting
            input.meals = meals
            return TaxTariffs.shared.breakdown(input)!.total
        }
        #expect(total(2701, commuting: 1_000) < total(2701))
        // Basel takes up to 3,200, the federation 3,300.
        #expect(total(2701, commuting: 3_300) == total(2701, commuting: 20_000))
        #expect(total(2701, meals: 3_200) == total(2701, meals: 9_000))
        // Ticino has no cap.
        #expect(total(5002, commuting: 8_000) < total(5002, commuting: 5_000))
        // Schwyz's flat deduction holds them already, so only the federal tax falls.
        let before = TaxTariffs.shared.breakdown(TaxCase(commune: 1372, salaries: [90_000], premiums: 5_000))!
        var input = TaxCase(commune: 1372, salaries: [90_000], premiums: 5_000)
        input.commuting = 2_000
        let after = TaxTariffs.shared.breakdown(input)!
        #expect(after.canton == before.canton && after.federal < before.federal)
        // Without a salary there is no way to work.
        var retired = TaxCase(commune: 2701, salaries: [], otherIncome: 60_000)
        let plain = TaxTariffs.shared.breakdown(retired)!
        retired.commuting = 3_000
        #expect(TaxTariffs.shared.breakdown(retired)! == plain)
    }

    @Test func generalDeductionsUpToTheirLimits() throws {
        func taxable(_ commune: Int, _ change: (inout TaxCase) -> Void = { _ in }) throws -> TaxBreakdown {
            var input = TaxCase(commune: commune, salaries: [90_000])
            change(&input)
            return try #require(TaxTariffs.shared.breakdown(input))
        }
        let zurich = try taxable(261)
        let parties = try taxable(261) { $0.parties = 30_000 }
        #expect(zurich.taxableFederal - parties.taxableFederal == 10_600)
        #expect(zurich.taxableCanton - parties.taxableCanton == 10_500)
        let training = try taxable(261) { $0.training = 30_000 }
        #expect(zurich.taxableFederal - training.taxableFederal == 13_000)
        #expect(zurich.taxableCanton - training.taxableCanton == 12_400)
        // Enough for the canton, too little for the federation
        let support = try taxable(261) { $0.support = 3_000 }
        #expect(zurich.taxableFederal == support.taxableFederal)
        #expect(zurich.taxableCanton - support.taxableCanton == 2_800)
    }

    @Test func everyCantonHasDeductionLimits() {
        let codes = Set(TaxTariffs.shared.communes.map(\.canton))
        #expect(codes.count == 26)
        // The federation's stand in only for a canton that is missing.
        #expect(codes.allSatisfy { DeductionLimits.canton($0) != .federal })
        #expect(DeductionLimits.canton("ZG").supportCounted(1_000) == 1_000)
        #expect(DeductionLimits.canton("ZG").supportCounted(9_000) == 3_400)
        #expect(DeductionLimits.canton("TI").supportCounted(5_000) == 0)
        #expect(DeductionLimits.canton("SG").supportCounted(9_000) == 0)
    }

    @Test func donationsFromAHundredFrancsToAFifthOfIncome() {
        #expect(TaxRules.donationsDeductible(paid: 99, netIncome: 50_000) == 0)
        #expect(TaxRules.donationsDeductible(paid: 100, netIncome: 50_000) == 100)
        #expect(TaxRules.donationsDeductible(paid: 12_000, netIncome: 50_000) == 10_000)
    }

    @Test func communeFromAnAddress() {
        let tariffs = TaxTariffs.shared
        #expect(tariffs.year == 2026 && tariffs.communes.count > 2_000)
        #expect(tariffs.commune(inAddress: "Rheingasse 12\n4058 Basel")?.id == 2701)
        #expect(tariffs.commune(inAddress: "Musterweg 1\n9999 Nirgendwo") == nil)
        #expect(tariffs.commune(inAddress: "") == nil)
        #expect(tariffs.breakdown(TaxCase(commune: 1_000_000, salaries: [80_000])) == nil)
    }
}
