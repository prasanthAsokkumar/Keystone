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
