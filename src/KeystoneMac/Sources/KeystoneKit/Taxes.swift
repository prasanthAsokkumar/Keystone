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
