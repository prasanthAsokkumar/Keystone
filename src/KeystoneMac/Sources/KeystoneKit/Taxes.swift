import Foundation

/// The Swiss tax rules Keystone uses to gather a tax year (S-031). A guide for filling in the return, not advice.
public enum TaxRules {
    /// Medical costs count only above this share of net income.
    public static let medicalShare: Decimal = 0.05

    /// Only up to the year's limit can be deducted, whatever was paid.
    public static func pillar3aDeductible(paid: Decimal, limit: Decimal) -> Decimal { max(0, min(paid, limit)) }

    /// The part of medical costs above 5% of net income.
    public static func medicalDeductible(costs: Decimal, netIncome: Decimal) -> Decimal {
        max(0, costs - medicalThreshold(netIncome: netIncome))
    }

    /// Donations count from CHF 100 in the year, up to 20% of net income.
    public static func donationsDeductible(paid: Decimal, netIncome: Decimal) -> Decimal {
        paid < MoneyFinder.donationMinimum ? 0 : min(paid, max(0, netIncome) * 20 / 100)
    }

    public static func medicalThreshold(netIncome: Decimal) -> Decimal { max(0, netIncome) * medicalShare }
}

extension DebtPlan {
    /// Interest paid in a calendar year: deductible as debt interest.
    public func interest(inYear year: Int) -> Decimal {
        steps.filter { $0.date.year == year }.reduce(0) { $0 + $1.interest }
    }
}

/// A filed document as the tax checklist sees it.
public struct TaxPaper: Sendable, Equatable {
    public let id: Int
    public let date: Day
    /// Title, sender and notes together.
    public let words: String
    public let memberID: Int?
    public let kind: DocumentKind

    public init(id: Int, date: Day, words: String, memberID: Int?, kind: DocumentKind) {
        self.id = id
        self.date = date
        self.words = words
        self.memberID = memberID
        self.kind = kind
    }
}

/// Finds the certificates a tax year needs among the filed documents.
public enum TaxPapers {
    public static let salaryWords = ["lohnausweis", "salary certificate", "certificat de salaire"]
    public static let bankWords = ["steuerauszug", "zinsausweis", "tax statement"]
    public static let buyInWords = ["einkauf", "buy-in", "rachat"]
    public static let premiumWords = ["prämienbestätigung", "praemienbestaetigung", "steuerbescheinigung", "premium statement", "attestation"]

    /// A paper about tax: its title or sender names tax, Steuer or impôt.
    public static func isAboutTax(_ words: String) -> Bool {
        ["tax", "steuer", "impôt", "impot"].contains { words.localizedCaseInsensitiveContains($0) }
    }

    /// Year-end papers arrive from January of the tax year until the end of May after it.
    public static func window(year: Int) -> ClosedRange<Day> { Day(year, 1, 1)...Day(year + 1, 5, 31) }

    /// The newest paper in the year's window that passes `match` and names one of `words` (any paper when `words` is empty).
    public static func find(_ papers: [TaxPaper], year: Int, words: [String], where match: (TaxPaper) -> Bool = { _ in true }) -> TaxPaper? {
        let window = window(year: year)
        return papers
            .filter { window.contains($0.date) && !namesOtherYear($0.words, year: year) && match($0) }
            .filter { paper in words.isEmpty || words.contains { paper.words.localizedCaseInsensitiveContains($0) } }
            .max { $0.date < $1.date }
    }

    /// "Lohnausweis 2025" filed in March 2026 is last year's certificate, not this year's.
    static func namesOtherYear(_ words: String, year: Int) -> Bool {
        let years = words.split { !$0.isNumber }.compactMap { Int($0) }.filter { (1990...2100).contains($0) }
        return !years.isEmpty && !years.contains(year)
    }
}

/// An estimate of a year's tax: from the commune's tariffs (S-077), or without a commune from the household's own rate
/// (S-032), which is a past year's total tax ÷ that year's income after the deductions Keystone knows of, or entered by hand.
public struct TaxEstimate: Sendable, Equatable {
    public enum Source: Sendable, Equatable {
        /// The assessment for this very year has come.
        case assessed
        /// The published tariffs of this year.
        case tariffs(Int)
        /// The rate of an earlier year's tax.
        case pastYear(Int, rate: Decimal)
        /// A rate in percent, entered by hand.
        case handRate(Decimal)
    }

    public let total: Decimal
    public let taxable: Decimal
    public let source: Source
    /// Tax payments booked for the year.
    public let paid: Decimal

    /// More to pay (positive) or back (negative).
    public var balance: Decimal { total - paid }
    /// Within CHF 200 or 3% of the tax, the instalments are about right.
    public var isAboutRight: Bool { abs(balance) < max(200, total * 0.03) }

    /// `taxable(year)` is a year's income minus known deductions. Nil when there is nothing to estimate from.
    public static func make(year: Int, assessments: [Int: Decimal], handRate: Decimal?, tariff: (total: Decimal, year: Int)? = nil, paid: Decimal,
                            taxable: (Int) -> Decimal) -> TaxEstimate? {
        let base = max(0, taxable(year))
        if let assessed = assessments[year], assessed > 0 {
            return TaxEstimate(total: assessed, taxable: base, source: .assessed, paid: paid)
        }
        if let tariff {
            return TaxEstimate(total: round(tariff.total), taxable: base, source: .tariffs(tariff.year), paid: paid)
        }
        guard base > 0 else { return nil }
        // The latest earlier year with a tax entered and income to work out its rate from.
        if let past = assessments.keys.filter({ $0 < year && taxable($0) > 0 && assessments[$0]! > 0 }).max() {
            let rate = assessments[past]! / taxable(past)
            return TaxEstimate(total: round(rate * base), taxable: base, source: .pastYear(past, rate: rate), paid: paid)
        }
        if let percent = handRate, percent > 0 {
            return TaxEstimate(total: round(percent / 100 * base), taxable: base, source: .handRate(percent), paid: paid)
        }
        return nil
    }

    static func round(_ value: Decimal) -> Decimal {
        var value = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return rounded
    }
}
