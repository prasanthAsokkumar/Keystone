import Foundation

/// Whose church tax is due, if any.
public enum TaxChurch: String, CaseIterable, Sendable {
    case none = "", protestant, roman, christian
}

/// A commune with its tax multipliers.
public struct TaxCommune: Sendable, Hashable, Identifiable {
    /// The federal statistics office's number.
    public let id: Int
    public let name: String
    /// Two letters, "BS".
    public let canton: String
    let income: [Double]
    let wealth: [Double]

    /// "Basel (BS)"; names that carry their canton already stay as they are.
    public var title: String { name.hasSuffix("(\(canton))") ? name : "\(name) (\(canton))" }
}

/// What a year's tax is worked out from, for people who file one return: a single person or a married couple.
public struct TaxCase: Sendable {
    public var commune: Int
    public var isCouple: Bool
    /// Ages on 31 December of children who count for the child deduction.
    public var childAges: [Int]
    /// Net salary per earner.
    public var salaries: [Double]
    public var otherIncome: Double
    /// Pillar 3a, buy-ins, debt interest, medical costs above 5%, donations: the same for canton and federation.
    public var deductions: Double
    public var childcare: Double
    /// The way to work and meals there, both up to a cap per earner.
    public var commuting = 0.0
    public var meals = 0.0
    /// Paid for job training, to political parties and for one person in need: canton and federation have their own limits (S-088).
    public var training = 0.0
    public var parties = 0.0
    public var support = 0.0
    /// Health insurance premiums, deductible up to a cap.
    public var premiums: Double
    /// Rent for the year; only Zug deducts part of it.
    public var rent: Double
    /// Assets minus debts on 31 December.
    public var wealth: Double
    /// One per adult.
    public var churches: [TaxChurch]

    public init(commune: Int, isCouple: Bool = false, childAges: [Int] = [], salaries: [Double], otherIncome: Double = 0, deductions: Double = 0,
                childcare: Double = 0, premiums: Double = 0, rent: Double = 0, wealth: Double = 0, churches: [TaxChurch] = []) {
        self.commune = commune
        self.isCouple = isCouple
        self.childAges = childAges
        self.salaries = salaries
        self.otherIncome = otherIncome
        self.deductions = deductions
        self.childcare = childcare
        self.premiums = premiums
        self.rent = rent
        self.wealth = wealth
        self.churches = churches
    }
}

/// A year's tax, split by who gets it.
public struct TaxBreakdown: Sendable, Equatable {
    public var federal = 0.0
    public var canton = 0.0
    public var commune = 0.0
    public var church = 0.0
    /// The small fixed tax per person some cantons ask.
    public var personal = 0.0
    /// The part of canton, commune and church that is wealth tax.
    public var ofWhichWealth = 0.0
    public var taxableFederal = 0.0
    public var taxableCanton = 0.0

    public init() {}
    public var total: Double { federal + canton + commune + church + personal }

    public static func + (a: TaxBreakdown, b: TaxBreakdown) -> TaxBreakdown {
        var sum = TaxBreakdown()
        for path in [\TaxBreakdown.federal, \.canton, \.commune, \.church, \.personal, \.ofWhichWealth, \.taxableFederal, \.taxableCanton] {
            sum[keyPath: path] = a[keyPath: path] + b[keyPath: path]
        }
        return sum
    }
}

/// The tariffs, deductions and multipliers of the federation, all cantons and all communes, bundled with the app, so
/// working out a tax never goes online (S-077). `tools/tax-rates.py` fetches them once a year.
///
/// Not covered: reliefs for low incomes (they matter most in Vaud), Valais communes' own indexing, the rental value of a home you own.
public struct TaxTariffs: Sendable {
    public static let shared = TaxTariffs(json: TaxRatesData.json)

    /// The tax year the rates are from; the latest known year is used for every year until new ones come.
    public let year: Int
    /// By name.
    public let communes: [TaxCommune]
    private let federal: Federal
    private let cantons: [String: Canton]
    private let byID: [Int: TaxCommune]

    init(json: String) {
        // Bundled with the app and read by every test: a fault here can't reach a user.
        let file = try! JSONDecoder().decode(File.self, from: Data(json.utf8))
        year = file.year
        federal = file.federal
        cantons = file.cantons
        communes = file.cantons.flatMap { code, canton in
            canton.communes.map { TaxCommune(id: $0.id, name: $0.name, canton: code, income: $0.income, wealth: $0.wealth ?? $0.income) }
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        byID = Dictionary(communes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    public func commune(_ id: Int) -> TaxCommune? { byID[id] }

    /// The commune an address names after its postcode ("4051 Basel"), if just one has that name.
    public func commune(inAddress address: String) -> TaxCommune? {
        for line in address.split(whereSeparator: \.isNewline).reversed() {
            guard let match = line.firstMatch(of: /(?:^|\D)\d{4}\s+(\S.*)$/) else { continue }
            let town = match.1.trimmingCharacters(in: .whitespaces)
            let found = communes.filter { $0.name.compare(town, options: .caseInsensitive) == .orderedSame || $0.title.compare(town, options: .caseInsensitive) == .orderedSame }
            return found.count == 1 ? found[0] : nil
        }
        return nil
    }

    public func breakdown(_ input: TaxCase) -> TaxBreakdown? {
        guard let commune = byID[input.commune], let canton = cantons[commune.canton] else { return nil }
        let children = Double(input.childAges.count)
        let isFamily = input.isCouple || !input.childAges.isEmpty
        var tax = TaxBreakdown()

        // Federal income tax
        tax.taxableFederal = federal.deductions.taxable(input, .federal)
        let federalTax = federal.income.tax(hundreds(tax.taxableFederal), input)
        tax.federal = max(0, federalTax - children * (federal.childCredit ?? 0))
        if tax.federal < 25 { tax.federal = 0 }

        // Cantonal and communal income tax: a simple tax times the year's multipliers
        tax.taxableCanton = canton.deductions.taxable(input, .canton(commune.canton))
        let quotient = isFamily ? children * (canton.quotientChild ?? 0) : 0
        var simple = canton.income.tax(tax.taxableCanton / (canton.incomeIndex ?? 1), input, extraSplit: quotient) * (canton.incomeIndex ?? 1)
        var simpleCommune = canton.communeIncome.map { $0.tax(tax.taxableCanton / (canton.communeIndex ?? 1), input) * (canton.communeIndex ?? 1) } ?? simple
        simple = max(0, simple - children * (canton.childCreditBeforeRate ?? 0))
        simpleCommune = max(0, simpleCommune - children * (canton.childCreditBeforeRate ?? 0))
        var cantonIncome = simple * (canton.incomeRate ?? commune.income[0]) / 100
        var communeIncome = simpleCommune * commune.income[1] / 100
        if isFamily, let rebate = canton.familyRebate {
            cantonIncome = max(0, cantonIncome - min(max(cantonIncome * rebate[0] / 100, rebate[1]), rebate[2]))
            communeIncome = max(0, communeIncome - min(max(communeIncome * rebate[0] / 100, rebate[1]), rebate[2]))
        }
        cantonIncome = max(0, cantonIncome - children * (canton.childCredit ?? 0))

        // Wealth tax
        let free = canton.wealthFree
        let wealth = max(0, input.wealth - ((input.isCouple ? free?.couple : isFamily ? free?.parent : free?.single) ?? 0) - children * (free?.child ?? 0))
        let simpleWealth = canton.wealth?.tax(wealth, input) ?? 0
        let cantonWealth = simpleWealth * (canton.wealthRate ?? commune.wealth[0]) / 100
        let communeWealth = simpleWealth * commune.wealth[1] / 100
        tax.canton = cantonIncome + cantonWealth
        tax.commune = communeIncome + communeWealth

        // Church tax: each adult's church gets that adult's share
        var churchWealth = 0.0
        let adults = input.isCouple ? 2.0 : 1.0
        for church in input.churches.prefix(Int(adults)) {
            guard let index = [TaxChurch.protestant: 2, .roman: 3, .christian: 4][church] else { continue }
            let rate = commune.income[index] / 100 / adults, wealthRate = commune.wealth[index] / 100 / adults
            switch canton.churchOn {
            case "canton": tax.church += cantonIncome * rate; churchWealth += cantonWealth * wealthRate
            case "commune": tax.church += communeIncome * rate; churchWealth += communeWealth * wealthRate
            case "income": tax.church += tax.taxableCanton * rate / 100; churchWealth += wealth * wealthRate * 0.0003
            // Basel-Landschaft: the Roman Catholic church takes a share of the tax, the others one of income and wealth.
            case "mixed" where church != .roman: tax.church += tax.taxableCanton * rate; churchWealth += wealth * wealthRate / 10
            default: tax.church += simple * rate; churchWealth += simpleWealth * wealthRate
            }
        }
        tax.church += churchWealth
        tax.ofWhichWealth = cantonWealth + communeWealth + churchWealth
        tax.personal = adults * (canton.personalTax ?? 0) + (canton.householdTax ?? 0)
        return tax
    }

    private func hundreds(_ value: Double) -> Double { (max(0, value) / 100).rounded(.down) * 100 }
}

// MARK: The bundled file

private struct File: Decodable {
    let year: Int
    let federal: Federal
    let cantons: [String: Canton]
}

private struct Federal: Decodable {
    let deductions: Deductions
    let income: Scales
    let childCredit: Double?
}

private struct Canton: Decodable {
    struct Commune: Decodable { let id: Int; let name: String; let income: [Double]; let wealth: [Double]? }
    struct Free: Decodable { let single, couple, parent, child: Double? }
    let communes: [Commune]
    let deductions: Deductions
    let income: Scales
    let communeIncome: Scales?
    let wealth: Scales?
    let wealthFree: Free?
    let incomeIndex, communeIndex, quotientChild, incomeRate, wealthRate: Double?
    let childCredit, childCreditBeforeRate, personalTax, householdTax: Double?
    let familyRebate: [Double]?
    let churchOn: String
}

/// [flat, percent, minimum, maximum]; 0 means there is none.
private struct Rule: Decodable {
    let flat, percent, minimum, maximum: Double

    init(from decoder: Decoder) throws {
        let values = try decoder.singleValueContainer().decode([Double].self)
        (flat, percent, minimum, maximum) = (values[0], values[1], values[2], values[3])
    }

    func amount(of base: Double) -> Double {
        let value = max(flat + base * percent / 100, minimum)
        return maximum > 0 ? min(value, maximum) : value
    }
}

private struct Deductions: Decodable {
    let job, second, childcare, single, couple, parent: Rule?
    let insuranceSingle, insuranceCouple, insuranceChild, ownCare, commuting, meals, rent, rentPercent, everyone, laterChild, parentChild: Double?
    let secondOfAll, laterForAll, jobCoversAll: Bool?
    /// [percent, single, couple, per child]: part of what the income falls short of the rest.
    let relief: [Double]?
    /// [from age, to age, amount]
    let children: [[Double]]?

    func taxable(_ input: TaxCase, _ limits: DeductionLimits) -> Double {
        let salaries = input.salaries.filter { $0 > 0 }
        let income = salaries.reduce(0, +) + input.otherIncome
        func job(_ salary: Double) -> Double { min(salary, self.job?.amount(of: salary) ?? 0) }
        let earners = Double(salaries.count)
        let flat = salaries.reduce(0) { $0 + job($1) }
        // A canton without a cap takes the actual cost of the way to work.
        let way = min(input.commuting, commuting.map { $0 * earners } ?? .infinity) + min(input.meals, (meals ?? 0) * earners)
        let work = earners == 0 ? 0 : jobCoversAll == true ? max(flat, way) : flat + way
        var rest = income - input.deductions - work
        rest -= limits.trainingCounted(input.training, earners: salaries.count) + limits.partiesCounted(input.parties) + limits.supportCounted(input.support)
        let kids = Double(input.childAges.count)
        rest -= min(input.premiums, ((input.isCouple ? insuranceCouple : insuranceSingle) ?? 0) + kids * (insuranceChild ?? 0))
        if input.isCouple, salaries.count > 1, let second {
            let lower = salaries.map { $0 - job($0) }.min() ?? 0
            rest -= min(lower, second.amount(of: secondOfAll == true ? income : lower))
        }
        rest -= min(input.childcare, childcare?.maximum ?? childcare?.flat ?? 0)
        // Looking after young children oneself counts where no one is paid for it.
        if input.childcare == 0 { rest -= Double(input.childAges.filter { $0 < 15 }.count) * (ownCare ?? 0) }
        if let rent, let rentPercent { rest -= min(rent, input.rent * rentPercent / 100) }
        if let relief {
            let line = (input.isCouple ? relief[2] : relief[1]) + kids * relief[3]
            rest -= max(0, line - rest - max(0, input.wealth) / 10) * relief[0] / 100
        }
        for (index, age) in input.childAges.sorted(by: >).enumerated() {
            rest -= (children ?? []).filter { Double(age) >= $0[0] && Double(age) <= $0[1] }.reduce(0) { $0 + $1[2] }
            if index >= 2 || (laterForAll == true && kids > 2) { rest -= laterChild ?? 0 }
        }
        let status = input.isCouple ? couple : kids > 0 ? parent ?? single : single
        rest -= (status?.amount(of: income) ?? 0) + (everyone ?? 0)
        if !input.isCouple { rest -= kids * (parentChild ?? 0) }
        return max(0, rest)
    }
}

private struct Scales: Decodable {
    let single, couple, parent: Scale?

    func tax(_ amount: Double, _ input: TaxCase, extraSplit: Double = 0) -> Double {
        let isFamily = input.isCouple || !input.childAges.isEmpty
        guard let scale = input.isCouple ? couple : isFamily ? parent : single else { return 0 }
        let split = isFamily ? scale.split + extraSplit : 1
        return split * scale.tax(amount / split)
    }
}

private struct Scale: Decodable {
    enum Kind: String, Decodable {
        /// From this amount on, tax so far plus a percentage of the rest.
        case bund
        /// The next so many francs at a percentage.
        case zuerich
        /// The whole amount at a percentage that rises between steps.
        case freiburg
        case flattax
        /// Basel-Landschaft's formula with a logarithm.
        case formel
    }

    let kind: Kind
    let split: Double
    let rows: [[Double]]

    func tax(_ amount: Double) -> Double {
        guard amount > 0 else { return 0 }
        switch kind {
        case .flattax: return amount * rows[0][1] / 100
        case .bund:
            guard let row = rows.last(where: { $0[0] <= amount }) else { return 0 }
            return row[2] + (amount - row[0]) * row[1] / 100
        case .zuerich:
            var left = amount, tax = 0.0
            for row in rows where left > 0 {
                let step = min(left, row[0])
                tax += step * row[1] / 100
                left -= step
            }
            return tax
        case .freiburg:
            guard let index = rows.lastIndex(where: { $0[0] <= amount }) else { return 0 }
            let row = rows[index]
            guard index + 1 < rows.count else { return amount * row[1] / 100 }
            let next = rows[index + 1]
            return amount * (row[1] + (next[1] - row[1]) * (amount - row[0]) / (next[0] - row[0])) / 100
        case .formel:
            guard let row = rows.last(where: { $0[0] <= amount }) else { return 0 }
            return max(0, row[1] * amount + row[2] * amount * (log(amount) - 1) + row[3])
        }
    }
}
