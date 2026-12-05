import Foundation

/// A savings goal's sums (S-030): how far it is and what to put aside each month. A port of the earlier GoalRow.
public struct GoalProgress: Sendable, Equatable {
    public let target: Decimal
    public let saved: Decimal
    public let targetDate: Day?
    public let today: Day

    public init(target: Decimal, saved: Decimal, targetDate: Day?, today: Day) {
        self.target = target
        self.saved = saved
        self.targetDate = targetDate
        self.today = today
    }

    public var isReached: Bool { saved >= target }

    /// 0…1, for the progress bar.
    public var fraction: Double { target <= 0 ? 0 : min(1, max(0, (saved / target).double)) }

    public var left: Decimal { max(0, target - saved) }

    /// Whole calendar months until the date, at least one so a goal due this month still has a figure.
    public var monthsLeft: Int? {
        targetDate.map { max(1, ($0.year - today.year) * 12 + $0.month - today.month) }
    }

    /// (target − saved) / months left, rounded up to whole francs; nil without a date or once reached.
    public var monthlyNeeded: Decimal? {
        guard let months = monthsLeft, !isReached else { return nil }
        return Self.roundUp(left / Decimal(months), to: 1)
    }

    /// Three months of living costs, rounded up to the next 100 francs: the usual advice for an emergency fund.
    public static func emergencyFund(livingCostsPerMonth: Decimal) -> Decimal {
        roundUp(max(0, livingCostsPerMonth) * 3, to: 100)
    }

    static func roundUp(_ value: Decimal, to step: Decimal) -> Decimal {
        var steps = value / step
        var rounded = Decimal()
        NSDecimalRound(&rounded, &steps, 0, .up)
        return rounded * step
    }
}
