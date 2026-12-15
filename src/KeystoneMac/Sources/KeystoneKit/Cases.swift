import Foundation

/// What a case is about (S-066). Stored by raw value.
public enum CaseKind: String, Codable, CaseIterable, Sendable {
    case cancelPolicy, cancelContract, disputeBill, instalments, warrantyClaim, refund, taxExtension

    public var isCancellation: Bool { self == .cancelPolicy || self == .cancelContract }
}

/// How a case ended. Stored by raw value.
public enum CaseOutcome: String, Codable, CaseIterable, Sendable {
    /// They confirmed or agreed.
    case accepted
    /// Closed without getting what was asked.
    case closed
}

/// Where a case stands, from its dates alone.
public enum CaseStage: Equatable, Sendable {
    /// The letter isn't sent yet.
    case draft
    /// Sent; the answer isn't due yet.
    case waiting
    /// Sent, and the day to chase the answer has come.
    case followUp
    case done(CaseOutcome)

    public static func of(sentOn: Day?, followUpOn: Day?, outcome: CaseOutcome?, today: Day) -> CaseStage {
        if let outcome { return .done(outcome) }
        guard sentOn != nil else { return .draft }
        return (followUpOn.map { $0 <= today } ?? false) ? .followUp : .waiting
    }
}

/// The dates around a letter (S-066). A guide: registered post usually arrives the next working day, but can wait a
/// week at the counter.
public enum CaseDates {
    /// Days an answer may take before it is chased.
    public static let answerDays = 21
    /// Days before a deadline a letter is best posted.
    public static let postingDays = 5
    /// What is left before the deadline when an answer is chased, so a second letter can still arrive.
    public static let secondChanceDays = 7

    /// Post by this day so it arrives in time.
    public static func postBy(arriveBy: Day) -> Day { arriveBy.adding(days: -postingDays) }

    /// Three weeks after sending, or sooner when the deadline would pass first; never within the first week.
    public static func followUp(sent: Day, arriveBy: Day?) -> Day {
        let usual = sent.adding(days: answerDays)
        guard let arriveBy, arriveBy >= sent else { return usual }
        let latest = arriveBy.adding(days: -secondChanceDays)
        return min(usual, max(latest, sent.adding(days: 7)))
    }

    /// An unsent letter needs attention once its deadline is in the notice window, or right away without one.
    public static func draftNeedsAttention(arriveBy: Day?, today: Day) -> Bool {
        arriveBy.map { $0.dayNumber - today.dayNumber <= AttentionWindow.noticeDays } ?? true
    }
}
