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

/// One time off sick: from a day to a last day, or still going on.
public struct SickSpell: Sendable, Equatable {
    public var from: Day
    /// The last day off; nil while still off.
    public var to: Day?
    public var certificateSent: Bool

    public init(from: Day, to: Day? = nil, certificateSent: Bool = false) {
        self.from = from
        self.to = to
        self.certificateSent = certificateSent
    }

    /// Still off today. A time off ending today is over: "Back at work" sets today as the last day.
    public func isOngoing(today: Day) -> Bool { from <= today && (to.map { $0 > today } ?? true) }

    /// The last day counted: the last day off, or today while still off.
    public func lastDay(today: Day) -> Day {
        guard let to else { return max(from, today) }
        return isOngoing(today: today) ? today : to
    }

    /// Days off, the first and last day included.
    public func days(today: Day) -> Int { lastDay(today: today).dayNumber - from.dayNumber + 1 }

    /// The day the certificate is due: day N of the time off.
    public func certificateDue(fromDay: Int) -> Day { from.adding(days: max(1, fromDay) - 1) }

    public func needsCertificate(today: Day, fromDay: Int) -> Bool {
        !certificateSent && days(today: today) >= max(1, fromDay)
    }

    /// Days off in each calendar year; a time off over New Year counts in both.
    public static func totals(_ spells: [SickSpell], today: Day) -> [(year: Int, days: Int)] {
        var byYear: [Int: Int] = [:]
        for spell in spells where spell.from <= today {
            let last = spell.lastDay(today: today)
            for year in spell.from.year...last.year {
                let start = max(spell.from, Day(year, 1, 1)), end = min(last, Day(year, 12, 31))
                byYear[year, default: 0] += end.dayNumber - start.dayNumber + 1
            }
        }
        return byYear.sorted { $0.key > $1.key }.map { (year: $0.key, days: $0.value) }
    }
}
