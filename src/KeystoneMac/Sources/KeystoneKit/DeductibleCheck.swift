import Foundation

/// Which deductible (Franchise) of basic health insurance costs a person the least (S-085). An insurer may lower the
/// premium by at most 70% of the extra risk someone takes on with a higher deductible (KVV art. 95), and most go that far.
/// Check yearly: the levels, the cap and the dates below.
public struct DeductibleCheck: Sendable, Equatable {
    public struct Option: Sendable, Equatable, Identifiable {
        public let deductible: Decimal
        /// About the premium for a year; nil when today's isn't known.
        public let premium: Decimal?
        /// Deductible and 10% share at the expected costs.
        public let ownCosts: Decimal
        /// A year against today's deductible: below zero is cheaper.
        public let difference: Decimal
        /// The most cost sharing can come to in a bad year.
        public let worstCase: Decimal
        public var id: Decimal { deductible }
        public var total: Decimal? { premium.map { $0 + ownCosts } }
    }

    public let options: [Option]
    public let current: Option
    public let best: Option

    /// Less than this isn't worth a change.
    public static let worthwhile: Decimal = 50
    public var saving: Decimal { -best.difference }
    public var shouldChange: Bool { saving >= Self.worthwhile }

    public static func levels(isChild: Bool) -> [Decimal] {
        isChild ? [0, 100, 200, 300, 400, 500, 600] : [300, 500, 1_000, 1_500, 2_000, 2_500]
    }

    /// The most the premium is lowered a year.
    static func discount(_ deductible: Decimal, isChild: Bool) -> Decimal {
        (deductible - levels(isChild: isChild)[0]) * 70 / 100
    }

    /// What someone pays of their medical costs themselves.
    public static func ownCosts(of medical: Decimal, deductible: Decimal, isChild: Bool) -> Decimal {
        min(medical, deductible) + min(max(0, medical - deductible) / 10, HealthCosts.shareCap(isChild: isChild))
    }

    /// Nil when today's deductible isn't one there is.
    public init?(deductible: Decimal?, yearlyPremium: Decimal, medicalCosts: Decimal, isChild: Bool) {
        guard let deductible, Self.levels(isChild: isChild).contains(deductible) else { return nil }
        func yearly(_ level: Decimal) -> Decimal {
            Self.ownCosts(of: medicalCosts, deductible: level, isChild: isChild) - Self.discount(level, isChild: isChild)
        }
        options = Self.levels(isChild: isChild).map { level in
            Option(deductible: level,
                   premium: yearlyPremium > 0 ? max(0, yearlyPremium + Self.discount(deductible, isChild: isChild) - Self.discount(level, isChild: isChild)) : nil,
                   ownCosts: Self.ownCosts(of: medicalCosts, deductible: level, isChild: isChild),
                   difference: yearly(level) - yearly(deductible),
                   worstCase: HealthCosts.maximum(deductible: level, isChild: isChild))
        }
        current = options.first { $0.deductible == deductible }!
        // Equally cheap: the lower one, which costs less in a bad year.
        best = options.min { ($0.difference, $0.deductible) < ($1.difference, $1.deductible) }!
    }

    /// Medical costs a year from which the lowest deductible is cheaper than the highest.
    public static func breakEven(isChild: Bool) -> Decimal {
        let levels = levels(isChild: isChild), low = levels[0], high = levels[levels.count - 1]
        // low + (costs − low) / 10 = costs − discount
        return ((low * 9 / 10 + discount(high, isChild: isChild)) * 10 / 9).cents
    }

    /// Medical costs behind a year's cost sharing: all of it up to the deductible, ten times as much above.
    /// Once the 10% share has reached its cap, the costs were this much or more.
    public static func medicalCosts(fromCostSharing sharing: Decimal, deductible: Decimal, isChild: Bool) -> Decimal {
        sharing <= deductible ? sharing : deductible + min(sharing - deductible, HealthCosts.shareCap(isChild: isChild)) * 10
    }

    /// When a change can start, and when the insurer must have it: a lower deductible by 30 November, like changing
    /// the insurer; a higher one by 31 December (KVV art. 94).
    public static func change(from current: Decimal, to new: Decimal, today: Day) -> (starts: Day, by: Day) {
        let by = new < current ? Day(today.year, 11, 30) : Day(today.year, 12, 31)
        return today <= by ? (Day(today.year + 1, 1, 1), by) : (Day(today.year + 2, 1, 1), Day(today.year + 1, 11, 30))
    }

    /// The weeks to look at it: next year's premiums are out from October, and 30 November is the last day to lower the
    /// deductible or change the insurer. In December only a higher deductible is still possible. The year it is for.
    public static func season(today: Day, raises: Bool) -> Int? {
        today.month == 10 || today.month == 11 || today.month == 12 && raises ? today.year + 1 : nil
    }
}
