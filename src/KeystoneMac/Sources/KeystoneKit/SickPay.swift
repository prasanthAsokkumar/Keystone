import Foundation

/// Swiss rules for pay during illness, as a guide (S-036). Without a daily sickness allowance insurance
/// (Krankentaggeld) the employer keeps paying for a limited time (OR 324a) once the job has lasted three months;
/// most courts use the Bern scale for how long. Contracts can say more, never less.
public enum SickPay {
    /// Most employers want a doctor's certificate from the third day; contracts say which day.
    public static let usualCertificateDay = 3

    public enum Span: Sendable, Equatable {
        case weeks(Int)
        case months(Int)
    }

    /// The pay the law guarantees in this year of service: 1st year 3 weeks, 2nd 1 month, 3rd–4th 2 months,
    /// 5th–9th 3 months, then a month more every 5 years. Nil in the first three months.
    public static func bernScale(started: Day, today: Day) -> Span? {
        guard today >= started.adding(months: 3) else { return nil }
        var years = today.year - started.year
        if today < started.adding(years: years) { years -= 1 }
        switch years {
        case 0: return .weeks(3)
        case 1: return .months(1)
        case 2, 3: return .months(2)
        default: return .months(3 + (years - 4) / 5)
        }
    }
}
