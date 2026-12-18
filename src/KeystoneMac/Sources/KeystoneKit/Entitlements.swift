import Foundation

/// Money Swiss households can ask for, and often have to ask for (S-081). The raw value is stored.
/// Figures from the AHV/IV leaflets 1.03, 5.01, 6.04 and 6.08: check them yearly.
public enum Entitlement: String, CaseIterable, Sendable, Identifiable {
    case premiumReduction, familyAllowance, trainingAllowance, parentLeave, ahvGaps, lostPension, careCredits, supplementaryBenefits

    public var id: String { rawValue }

    /// The least a canton may pay, a month.
    public static let childMinimum: Decimal = 215, trainingMinimum: Decimal = 268

    /// When it is worth checking again; nil when once is enough.
    public var recheckMonths: Int? {
        switch self {
        case .premiumReduction, .familyAllowance, .trainingAllowance, .careCredits, .supplementaryBenefits: 12
        case .ahvGaps: 48
        case .parentLeave, .lostPension: nil
        }
    }

    /// The members it may be for; nil when it is for the household as a whole. Empty when it doesn't fit anyone.
    /// Someone without a birth date counts as an adult of working age.
    public func fits(birthDates: [Day?], today: Day) -> [Int]? {
        func members(_ match: (Day?) -> Bool) -> [Int] { birthDates.indices.filter { match(birthDates[$0]) } }
        func age(_ born: Day) -> Int {
            let years = today.year - born.year
            return (today.month, today.day) < (born.month, born.day) ? years - 1 : years
        }
        switch self {
        case .premiumReduction, .careCredits: return nil
        case .familyAllowance: return members { $0.map { $0 <= today && age($0) < 16 } ?? false }
        case .trainingAllowance: return members { $0.map { (16..<25).contains(age($0)) } ?? false }
        case .parentLeave: return members { $0.map { $0 <= today && $0.adding(months: 6) >= today } ?? false }
        case .ahvGaps: return members { $0.map { (21..<65).contains(age($0)) } ?? true }
        case .lostPension: return members { $0.map { age($0) >= 25 } ?? true }
        case .supplementaryBenefits: return members { $0.map { age($0) >= 65 } ?? false }
        }
    }
}

/// What was checked, kept as lines: "ahvGaps 2026-12-19", or "careCredits never" when it doesn't apply.
public enum EntitlementLog {
    public enum State: Equatable, Sendable {
        case open
        /// Checked; comes back on that day, or never.
        case checked(again: Day?)
        case notForUs
    }

    public static func state(of item: Entitlement, in lines: [String], today: Day) -> State {
        guard let value = lines.last(where: { $0.hasPrefix(item.rawValue + " ") })?.split(separator: " ").last else { return .open }
        if value == "never" { return .notForUs }
        let parts = value.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return .open }
        guard let months = item.recheckMonths else { return .checked(again: nil) }
        let again = Day(parts[0], parts[1], parts[2]).adding(months: months)
        return again <= today ? .open : .checked(again: again)
    }

    /// `on` nil means it doesn't apply.
    public static func set(_ item: Entitlement, on day: Day?, in lines: [String]) -> [String] {
        clear(item, in: lines) + ["\(item.rawValue) \(day.map { "\($0.year)-\($0.month)-\($0.day)" } ?? "never")"]
    }

    public static func clear(_ item: Entitlement, in lines: [String]) -> [String] {
        lines.filter { !$0.hasPrefix(item.rawValue + " ") }
    }
}
