import Foundation

/// Where an entry can be dropped or moved to (S-058): a Transactions tab, or the place that lists its category.
public enum EntryDropTarget: String, CaseIterable, Sendable {
    case income, expenses, recurring, insurance, taxes
}

/// What decides which tab and place an entry is on.
public struct EntryShape: Equatable, Sendable {
    public var kind: EntryKind
    public var recurrence: Recurrence
    public var category: String

    public init(kind: EntryKind, recurrence: Recurrence, category: String) {
        self.kind = kind
        self.recurrence = recurrence
        self.category = category
    }
}

/// Which place lists a paper. `auto` follows its type, title and sender; the others are the user's choice by drag.
public enum PaperSection: String, Codable, CaseIterable, Sendable {
    case auto = "", insurance, taxes, general
}

/// The decisions behind every drop in Keystone (S-058), kept apart from the views so each can be tested.
public enum Drops {
    /// What an entry becomes when dropped on a target; nil when the drop changes nothing or makes no sense
    /// (a transfer moves money between accounts and stays a transfer).
    public static func entry(_ shape: EntryShape, onto target: EntryDropTarget) -> EntryShape? {
        guard shape.kind != .transfer else { return nil }
        var next = shape
        switch target {
        case .income:
            next.kind = .income
            next.category = keep(shape.category, unlessBuiltInFor: .expense)
        case .expenses:
            next.kind = .expense
            next.recurrence = .oneTime
            next.category = keep(shape.category, unlessBuiltInFor: .income)
        case .recurring:
            next.kind = .expense
            if !shape.recurrence.isRecurring { next.recurrence = .monthly }
            next.category = keep(shape.category, unlessBuiltInFor: .income)
        case .insurance:
            next.kind = .expense
            next.category = shape.category == "Health insurance" ? "Health insurance" : "Other insurance"
        case .taxes:
            next.kind = .expense
            next.category = "Taxes"
        }
        return next == shape ? nil : next
    }

    /// A built-in category of the other kind would be wrong after the move ("Salary" on an expense): it becomes "Other".
    /// The household's own categories stay, as do the ones both kinds share.
    private static func keep(_ category: String, unlessBuiltInFor other: EntryKind) -> String {
        let otherList = other == .income ? Categories.income : Categories.expense
        let ownList = other == .income ? Categories.expense : Categories.income
        return otherList.contains(category) && !ownList.contains(category) ? "Other" : category
    }

    /// Whether a paper is listed under Insurance or Taxes: the user's drop wins over the guess.
    public static func isInsurance(section: PaperSection, guessed: Bool) -> Bool {
        section == .insurance || section == .auto && guessed
    }

    public static func isTax(section: PaperSection, guessed: Bool) -> Bool {
        section == .taxes || section == .auto && guessed
    }

    /// Tasks keep their due-date order: one can only take the place of another due the same day (or both undated),
    /// and only among open ones, so a drag never changes a due date.
    public static func canReorderTasks(due: Day?, onto targetDue: Day?, bothOpen: Bool) -> Bool {
        bothOpen && due == targetDue
    }
}
