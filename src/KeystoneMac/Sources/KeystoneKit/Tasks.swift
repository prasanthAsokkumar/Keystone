import Foundation

/// How often a task comes back once it is done (S-042). Stored by name.
public enum TaskRepeat: String, Codable, CaseIterable, Sendable {
    case never, weekly, monthly, quarterly, yearly

    public var repeats: Bool { self != .never }

    /// The due date after `due`: the next task of a repeating one is due one step after the last due date, not after
    /// the day it was ticked, so a weekly task stays on its weekday.
    public func next(after due: Day) -> Day {
        switch self {
        case .never: due
        case .weekly: due.adding(days: 7)
        case .monthly: due.adding(months: 1)
        case .quarterly: due.adding(months: 3)
        case .yearly: due.adding(years: 1)
        }
    }
}

/// A task's state on a day, as plain values.
public struct TaskState: Sendable, Equatable {
    public var due: Day?
    public var completedOn: Day?

    public init(due: Day?, completedOn: Day? = nil) {
        self.due = due
        self.completedOn = completedOn
    }

    public var isDone: Bool { completedOn != nil }

    public func isOverdue(today: Day) -> Bool { !isDone && (due.map { $0 < today } ?? false) }

    /// Open and due within the next `days` days, or already overdue.
    public func isDue(within days: Int, today: Day) -> Bool {
        !isDone && (due.map { $0 <= today.adding(days: days) } ?? false)
    }
}
