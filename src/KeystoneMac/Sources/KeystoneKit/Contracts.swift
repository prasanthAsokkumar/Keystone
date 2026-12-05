import Foundation

/// The kinds of contract a household has besides insurance (S-020). Stored by raw value.
public enum ContractKind: String, Codable, CaseIterable, Sendable {
    case mobile, internet, tv, electricity, rent, leasing, gym, streaming, membership, other

    /// Usual Swiss notice periods: rent 3 months to the official dates, leasing and telecoms 2, the rest 1.
    public var defaultNoticeMonths: Int {
        switch self {
        case .rent: 3
        case .leasing, .mobile, .internet, .tv: 2
        case .electricity, .gym, .streaming, .membership, .other: 1
        }
    }

    /// The expense category its cost belongs in.
    public var category: String {
        switch self {
        case .mobile, .internet, .tv, .streaming, .gym, .membership: "Subscriptions"
        case .electricity: "Bills"
        case .rent: "Rent"
        case .leasing: "Transport"
        case .other: "Other"
        }
    }
}

/// One notice deadline in the next months, from a contract or an insurance policy.
public struct DeadlineItem: Sendable, Equatable {
    public var title: String
    public var detail: String
    public var cancelBy: Day
    public var end: Day

    public init(title: String, detail: String, cancelBy: Day, end: Day) {
        self.title = title
        self.detail = detail
        self.cancelBy = cancelBy
        self.end = end
    }
}

public enum Deadlines {
    /// Deadlines from today up to 12 months ahead, soonest first: contracts' and insurance policies' together.
    public static func nextYear(_ items: [DeadlineItem], today: Day) -> [DeadlineItem] {
        let last = today.adding(months: 12)
        return items.filter { $0.cancelBy >= today && $0.cancelBy <= last }.sorted { $0.cancelBy < $1.cancelBy }
    }

    /// A contract with no fixed term can be cancelled any time: given today, it ends after the notice period.
    public static func earliestEnd(noticeMonths: Int, today: Day) -> Day {
        today.adding(months: noticeMonths)
    }
}
