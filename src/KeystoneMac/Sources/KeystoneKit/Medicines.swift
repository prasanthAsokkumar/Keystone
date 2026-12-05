import Foundation

/// How a medicine is taken and how long the supply lasts (S-035). A port of the earlier Medicine rules.
public struct MedicineSupply: Sendable, Equatable {
    /// Units each time, like 1 or 0.5 tablets.
    public var dose: Decimal
    public var morning, noon, evening, night: Bool
    /// Only when needed: no daily use, so no running-out date.
    public var asNeeded: Bool
    /// Units on hand when last counted (or refilled) on `countedOn`.
    public var stock: Decimal?
    public var countedOn: Day?

    public init(dose: Decimal = 1, morning: Bool = false, noon: Bool = false, evening: Bool = false, night: Bool = false,
                asNeeded: Bool = false, stock: Decimal? = nil, countedOn: Day? = nil) {
        self.dose = dose
        self.morning = morning
        self.noon = noon
        self.evening = evening
        self.night = night
        self.asNeeded = asNeeded
        self.stock = stock
        self.countedOn = countedOn
    }

    public var timesPerDay: Int { [morning, noon, evening, night].filter { $0 }.count }

    /// Units used a day; 0 when only taken as needed.
    public var perDay: Decimal { asNeeded ? 0 : dose * Decimal(timesPerDay) }

    /// Units left on a day, counting down from the last count.
    public func stock(on day: Day) -> Decimal? {
        guard let stock, let countedOn else { return nil }
        let days = max(0, day.dayNumber - countedOn.dayNumber)
        return max(0, stock - perDay * Decimal(days))
    }

    /// The last day there is enough for a full day: the counted day plus stock ÷ daily dose, less the day itself.
    /// Nil when not counted or taken as needed.
    public var runsOutOn: Day? {
        guard let stock, let countedOn, perDay > 0 else { return nil }
        var days = stock / perDay, whole = Decimal()
        NSDecimalRound(&whole, &days, 0, .down)
        return countedOn.adding(days: max(0, NSDecimalNumber(decimal: whole).intValue - 1))
    }

    /// After "Refilled" today: what is left now plus one pack, counted today.
    public func refilled(packSize: Decimal, today: Day) -> MedicineSupply {
        var next = self
        next.stock = (stock(on: today) ?? 0) + packSize
        next.countedOn = today
        return next
    }

    /// Days ahead a running-out medicine shows on the Overview and as a reminder.
    public static let alertDays = 7
}
