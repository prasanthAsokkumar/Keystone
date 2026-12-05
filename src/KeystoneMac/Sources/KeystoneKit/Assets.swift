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
