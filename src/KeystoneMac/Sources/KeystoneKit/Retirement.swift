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
