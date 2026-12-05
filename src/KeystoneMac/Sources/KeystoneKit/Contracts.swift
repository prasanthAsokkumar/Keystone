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

/// Dates to act on in time: passport, ID, driving licence, MFK, tyres, vignette (S-021). Stored by raw value.
public enum ImportantDateKind: String, Codable, CaseIterable, Sendable {
    case passport, idCard, drivingLicence, mfk, tyres, vignette, other

    /// How many days ahead to be reminded: a new passport takes weeks.
    public var defaultLeadDays: Int {
        switch self {
        case .passport: 90
        case .idCard, .drivingLicence, .mfk: 60
        case .vignette: 30
        case .tyres, .other: 14
        }
    }

    /// Tyres change twice a year and the vignette every year; documents get a new date when renewed.
    public var defaultRepeatMonths: Int {
        switch self {
        case .tyres: 6
        case .vignette: 12
        case .passport, .idCard, .drivingLicence, .mfk, .other: 0
        }
    }
}

public enum ImportantDates {
    /// The date's next time: a repeating date that has passed moves on by its repeat; others stay.
    public static func next(_ date: Day, repeatMonths: Int, today: Day) -> Day {
        guard repeatMonths > 0 else { return date }
        var next = date
        var step = 1
        while next < today {
            next = date.adding(months: repeatMonths * step)
            step += 1
        }
        return next
    }

    /// The day to be reminded: the lead time before the next time.
    public static func remindOn(_ date: Day, leadDays: Int) -> Day { date.adding(days: -leadDays) }
}

/// How long something bought is covered (S-022): 2 years under Swiss law unless the shop gives more.
public enum WarrantyTerm {
    public static let defaultMonths = 24

    public static func until(purchased: Day, months: Int) -> Day { purchased.adding(months: months) }

    /// Covered up to and including the last day.
    public static func isCovered(purchased: Day, months: Int, today: Day) -> Bool { today <= until(purchased: purchased, months: months) }
}
