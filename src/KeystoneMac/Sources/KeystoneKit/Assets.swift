import Foundation

/// What an asset is (S-025). Stored by raw value.
public enum AssetKind: String, Codable, CaseIterable, Sendable {
    case shares, fund, crypto, property, vehicle, valuables, moneyLent, other

    /// Shares, funds and crypto are held in units.
    public var hasUnits: Bool { self == .shares || self == .fund || self == .crypto }
}

/// An asset's values over time: one per day, the latest on or before a day counts (S-025).
public enum AssetValues {
    /// Adds a value, replacing one on the same day.
    public static func setting(_ value: Decimal, on day: Day, in values: [(date: Day, value: Decimal)]) -> [(date: Day, value: Decimal)] {
        (values.filter { $0.date != day } + [(day, value)]).sorted { $0.date < $1.date }
    }

    public static func value(on day: Day, in values: [(date: Day, value: Decimal)]) -> Decimal? {
        values.filter { $0.date <= day }.max { $0.date < $1.date }?.value
    }

    /// The latest value minus the one before it; nil with fewer than two.
    public static func change(_ values: [(date: Day, value: Decimal)]) -> Decimal? {
        let sorted = values.sorted { $0.date < $1.date }
        guard sorted.count >= 2 else { return nil }
        return sorted[sorted.count - 1].value - sorted[sorted.count - 2].value
    }

    /// True when the latest value is more than a year old: time to look it up again.
    public static func isStale(lastDate: Day?, today: Day) -> Bool {
        guard let lastDate else { return false }
        return lastDate.adding(years: 1) < today
    }
}

/// Units held as dated lines: bought, vested (RSUs) or sold (negative). Lines after a day don't count yet.
public enum AssetUnits {
    public static func units(on day: Day, lines: [(date: Day, units: Decimal)]) -> Decimal {
        lines.filter { $0.date <= day }.reduce(0) { $0 + $1.units }
    }
}

/// What the household is worth on a day and what it is made of (S-026).
public struct NetWorthPoint: Sendable, Equatable {
    public var date: Day
    public var cash: Decimal
    public var retirement: Decimal
    public var assets: Decimal
    public var debts: Decimal

    public init(date: Day, cash: Decimal, retirement: Decimal, assets: Decimal, debts: Decimal) {
        self.date = date
        self.cash = cash
        self.retirement = retirement
        self.assets = assets
        self.debts = debts
    }

    /// Cash + retirement savings + assets − debts.
    public var total: Decimal { cash + retirement + assets - debts }
}

public enum NetWorth {
    /// Month ends over the last `months` months, ending with today itself.
    public static func days(months: Int = 24, today: Day) -> [Day] {
        (1..<months).reversed().map { today.monthStart.adding(months: -$0 + 1).adding(days: -1) } + [today]
    }

    public static func series(_ days: [Day], cash: (Day) -> Decimal, retirement: (Day) -> Decimal,
                              assets: (Day) -> Decimal, debts: (Day) -> Decimal) -> [NetWorthPoint] {
        days.map { NetWorthPoint(date: $0, cash: cash($0), retirement: retirement($0), assets: assets($0), debts: debts($0)) }
    }
}
