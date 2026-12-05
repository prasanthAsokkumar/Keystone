import Foundation

/// The Swiss retirement provision an account belongs to (S-027). Stored by raw value.
public enum PensionPillar: String, Codable, CaseIterable, Sendable {
    /// 1st pillar: the state pension. Its letters project a pension rather than show savings.
    case ahv
    /// 2nd pillar: the employer's pension fund (BVG, Pensionskasse).
    case pensionFund
    /// 2nd pillar money parked between jobs (Freizügigkeitskonto).
    case vestedBenefits
    /// Tax-privileged private pension.
    case pillar3a
    /// Other private savings for retirement, like a life insurance.
    case pillar3b

    public var hasSavings: Bool { self != .ahv }
}

/// One yearly letter's balance, for totals.
public struct StatementFigure: Sendable {
    public var date: Day
    public var balance: Decimal

    public init(date: Day, balance: Decimal) {
        self.date = date
        self.balance = balance
    }
}

public enum RetirementSavings {
    /// The latest statement on or before a day, per account.
    public static func latest(_ statements: [StatementFigure], on day: Day) -> StatementFigure? {
        statements.filter { $0.date <= day }.max { $0.date < $1.date }
    }

    /// Retirement savings on a day: the latest statement of each account with savings, added up.
    public static func total(_ accounts: [(pillar: PensionPillar, statements: [StatementFigure])], on day: Day) -> Decimal {
        accounts.filter(\.pillar.hasSavings).reduce(0) { $0 + (latest($1.statements, on: day)?.balance ?? 0) }
    }
}

/// Swiss retirement rules. A guide, not advice; the 3a limits need updating each year (S-028, S-029).
public enum SwissPension {
    /// Reference age for AHV and pension funds.
    public static let retirementAge = 65
    /// 3a money can be drawn at the earliest five years before the reference age.
    public static let pillar3aEarliestWithdrawalAge = 60
    /// Legal minimum share of the mandatory BVG savings paid out yearly as pension.
    public static let minimumConversionRate = Decimal(string: "0.068")!
    public static let pillar3aCategory = "Pillar 3a"

    /// Most that can be paid into 3a per person and year, set by the Federal Council: (with, without a pension fund).
    /// **Update yearly.** The latest known year is used for later years.
    private static let pillar3aLimits: [Int: (withFund: Decimal, withoutFund: Decimal)] = [
        2021: (6_883, 34_416), 2022: (6_883, 34_416),
        2023: (7_056, 35_280), 2024: (7_056, 35_280),
        2025: (7_258, 36_288), 2026: (7_258, 36_288),
    ]

    public static var latestKnownLimitYear: Int { pillar3aLimits.keys.max()! }

    /// Without a pension fund (self-employed) it is 20% of net earned income, up to this maximum.
    public static func pillar3aLimit(year: Int, hasPensionFund: Bool) -> Decimal {
        let known = pillar3aLimits.keys.filter { $0 <= year }.max() ?? pillar3aLimits.keys.min()!
        let limits = pillar3aLimits[known]!
        return hasPensionFund ? limits.withFund : limits.withoutFund
    }

    /// What to pay into 3a from money left at a month's end: whole 50 francs, no more than the room left; 0 under 50.
    public static func monthEndPillar3a(leftThisMonth: Decimal, roomLeft: Decimal) -> Decimal {
        guard leftThisMonth >= 50, roomLeft > 0 else { return 0 }
        var fifties = leftThisMonth / 50, whole = Decimal()
        NSDecimalRound(&whole, &fifties, 0, .down)
        return min(whole * 50, roomLeft)
    }

    /// The suggestion shows in a month's last 7 days, but not in December, which has its own reminder.
    public static func isMonthEndWindow(_ today: Day) -> Bool {
        today.month != 12 && Day.daysIn(year: today.year, month: today.month) - today.day < 7
    }

    /// Income minus spending this calendar month, without transfers or borrowed money.
    public static func monthLeftOver(_ entries: [EntryRecord], today: Day) -> Decimal {
        let start = today.monthStart
        let times = Schedule.expand(entries.filter { !$0.isTransfer && !$0.isBorrowing }, from: start,
                                    to: start.adding(months: 1).adding(days: -1))
        return times.reduce(0) { $0 + $1.signedAmount }
    }
}
