import Foundation

/// When a contract that runs for a term must be cancelled; shared by insurance and other contracts (S-017, S-020).
public enum NoticeDeadline {
    /// The next term end that can still be cancelled in time, and the last day the cancellation must arrive:
    /// term end + 1 day − notice months − 1 day. A term that renews by itself moves on to next year's once
    /// this year's deadline has passed. Nil without a term end, or when a term that doesn't renew is over.
    public static func next(termEnd: Day?, renews: Bool, noticeMonths: Int, today: Day) -> (end: Day, cancelBy: Day)? {
        guard var end = termEnd else { return nil }
        func cancelBy(_ termEnd: Day) -> Day { termEnd.adding(days: 1).adding(months: -noticeMonths).adding(days: -1) }
        if renews {
            while cancelBy(end) < today { end = end.adding(months: 12) }
        } else if end < today {
            return nil
        }
        return (end, cancelBy(end))
    }
}

/// The kinds of insurance a Swiss household has. Stored by raw value.
public enum InsuranceKind: String, Codable, CaseIterable, Sendable {
    case healthBasic, healthSupplementary, accident, householdLiability, householdContents, privateLiability
    case building, car, legalProtection, life, incomeProtection, travel, pet, other

    /// The expense category premiums of this kind belong in.
    public var category: String {
        self == .healthBasic || self == .healthSupplementary ? "Health insurance" : "Other insurance"
    }

    /// Typical Swiss notice periods: basic health insurance by 30 November for 1 January (1 month), others 3 months.
    public var defaultNoticeMonths: Int { self == .healthBasic ? 1 : 3 }

    public var isHealth: Bool { self == .healthBasic || self == .healthSupplementary }
}

public enum Premiums {
    /// The premium for a whole year.
    public static func yearly(_ premium: Decimal, every recurrence: Recurrence) -> Decimal {
        switch recurrence {
        case .monthly: premium * 12
        case .quarterly: premium * 4
        case .yearly, .oneTime: premium
        }
    }
}

/// Health costs per calendar year and person: premiums, cost sharing, and the most cost sharing can reach (S-018).
public enum HealthCosts {
    /// The own share is 10% of costs above the deductible, capped at CHF 700 a year for adults, 350 for children.
    public static func shareCap(isChild: Bool) -> Decimal { isChild ? 350 : 700 }

    /// The most a person pays themselves in a year: deductible + the capped 10% share.
    public static func maximum(deductible: Decimal, isChild: Bool) -> Decimal { deductible + shareCap(isChild: isChild) }

    /// Children under Swiss health insurance: up to the year they turn 18.
    public static func isChild(birthDate: Day?, in year: Int) -> Bool {
        guard let birthDate else { return false }
        return year - birthDate.year <= 18
    }

    /// Cost-sharing bills (Leistungsabrechnungen) say so in their title, or come from a health insurer and aren't premiums.
    public static func isCostSharing(title: String, sender: String, healthInsurers: [String]) -> Bool {
        let words = ["leistungsabrechnung", "kostenbeteiligung", "cost sharing", "participation aux coûts", "decompte de prestations",
                     "décompte de prestations", "selbstbehalt", "franchise"]
        if words.contains(where: { title.localizedCaseInsensitiveContains($0) }) { return true }
        let premium = ["prämie", "praemie", "premium", "prime"].contains { title.localizedCaseInsensitiveContains($0) }
        return !premium && healthInsurers.contains { DuplicateFinder.sameSender($0, sender) }
    }

    public struct Person: Equatable, Sendable {
        public let premiums: Decimal
        public let costSharing: Decimal
        /// Nil without a basic health policy with a deductible.
        public let maximum: Decimal?
        /// What cost sharing can still add this year.
        public var stillPossible: Decimal? { maximum.map { max(0, $0 - costSharing) } }
        public var total: Decimal { premiums + costSharing }
    }

    public static func person(premiums: [Decimal], costSharing: [Decimal], deductible: Decimal?, isChild: Bool) -> Person {
        Person(premiums: premiums.reduce(0, +), costSharing: costSharing.reduce(0, +),
               maximum: deductible.map { maximum(deductible: $0, isChild: isChild) })
    }
}
