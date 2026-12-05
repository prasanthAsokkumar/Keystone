import Foundation

public enum EntryKind: String, Codable, Sendable, CaseIterable {
    case expense, income, transfer
}

/// How often an entry happens. Stored by name.
public enum Recurrence: String, Codable, Sendable, CaseIterable {
    case oneTime, monthly, quarterly, yearly

    /// Months between times, or 0 for a one-time entry.
    public var intervalMonths: Int {
        switch self {
        case .oneTime: 0
        case .monthly: 1
        case .quarterly: 3
        case .yearly: 12
        }
    }

    public var isRecurring: Bool { self != .oneTime }
}

/// An entry as the rules see it: a plain value, so the logic runs without SwiftData.
public struct EntryRecord: Sendable, Hashable {
    public var id: Int
    public var description: String
    public var category: String
    public var amount: Decimal
    public var kind: EntryKind
    public var recurrence: Recurrence
    /// The date of a one-time entry, or the first time of a recurring one.
    public var date: Day
    public var endDate: Day?
    /// nil means the first (main) account.
    public var accountID: Int?
    public var toAccountID: Int?
    public var memberID: Int?
    /// Single times that differ: the regular date → that time's amount, or nil when it's skipped.
    public var changes: [Day: Decimal?]
    /// Made from a debt's plan, never entered (S-023).
    public var isDebtPayment: Bool

    public init(id: Int, description: String = "", category: String = "", amount: Decimal, kind: EntryKind,
                recurrence: Recurrence = .oneTime, date: Day, endDate: Day? = nil, accountID: Int? = nil,
                toAccountID: Int? = nil, memberID: Int? = nil, changes: [Day: Decimal?] = [:], isDebtPayment: Bool = false) {
        self.id = id
        self.description = description
        self.category = category
        self.amount = amount
        self.kind = kind
        self.recurrence = recurrence
        self.date = date
        self.endDate = endDate
        self.accountID = accountID
        self.toAccountID = toAccountID
        self.memberID = memberID
        self.changes = changes
        self.isDebtPayment = isDebtPayment
    }

    public var isIncome: Bool { kind == .income }
    public var isTransfer: Bool { kind == .transfer }
    public var isRecurring: Bool { recurrence.isRecurring }
    /// Money borrowed under a debt: it adds to cash but isn't earned.
    public var isBorrowing: Bool { isDebtPayment && isIncome }

    /// The effect on the household's cash: transfers move money but don't change it.
    public func signed(_ amount: Decimal) -> Decimal {
        isIncome ? amount : isTransfer ? 0 : -amount
    }

    /// Repeating and running now: started and not ended.
    public func isRunning(on today: Day) -> Bool {
        isRecurring && date <= today && (endDate.map { $0 >= today } ?? true)
    }

    /// What a recurring entry brings in or costs per month on average (a yearly 1'200 is 100).
    public var signedMonthlyAmount: Decimal {
        isRecurring ? signed(amount) / Decimal(recurrence.intervalMonths) : 0
    }
}

/// One dated time of an entry. `amount` is this time's own amount, which a change can make differ.
public struct Occurrence: Sendable, Hashable {
    public let date: Day
    public let entry: EntryRecord
    public let amount: Decimal

    public var signedAmount: Decimal { entry.signed(amount) }
}

public enum Schedule {
    /// The regular dates of an entry within [from, to], without changes or skips.
    public static func regularDates(_ entry: EntryRecord, from: Day, to: Day) -> [Day] {
        guard entry.isRecurring else { return entry.date >= from && entry.date <= to ? [entry.date] : [] }
        let last = entry.endDate.map { min($0, to) } ?? to
        var dates: [Day] = []
        var i = 0
        while true {
            // Always offset from the start date, so a 31st keeps landing on month ends.
            let date = entry.date.adding(months: i * entry.recurrence.intervalMonths)
            if date > last { break }
            if date >= from { dates.append(date) }
            i += 1
        }
        return dates
    }

    /// Every time within [from, to], in date order. Skipped times are left out; changed times carry their amount.
    public static func expand(_ entries: some Sequence<EntryRecord>, from: Day, to: Day) -> [Occurrence] {
        var result: [Occurrence] = []
        for entry in entries {
            for date in regularDates(entry, from: from, to: to) {
                if let change = entry.changes[date] {
                    guard let amount = change else { continue }
                    result.append(Occurrence(date: date, entry: entry, amount: amount))
                } else {
                    result.append(Occurrence(date: date, entry: entry, amount: entry.amount))
                }
            }
        }
        // Stable by date, as the earlier app's List.Sort keeps equal dates in input order for small lists.
        return result.enumerated().sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }.map(\.element)
    }
}
