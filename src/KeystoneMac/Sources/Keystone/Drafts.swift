import Foundation
import SwiftData
import KeystoneKit

/// What the entry form holds while someone types. Saved into an `Entry` only on Add or Save.
struct EntryDraft: Equatable {
    var editing: PersistentIdentifier?
    var kind: EntryKind = .expense
    var account: PersistentIdentifier?
    var toAccount: PersistentIdentifier?
    var summary = ""
    var amountText = ""
    var member: PersistentIdentifier?
    var category = ""
    var recurrence: Recurrence = .oneTime
    var date = Date.now
    var hasEnd = false
    var endDate = Date.now
    /// Errors show only after the first Add, so an empty form doesn't start out red.
    var showErrors = false

    var amount: Decimal? { Money.parse(amountText).flatMap { $0 > 0 ? $0 : nil } }
    var day: Day { Day(date) }
    var endDay: Day? { recurrence.isRecurring && hasEnd ? Day(endDate) : nil }

    var summaryError: String? {
        kind != .transfer && summary.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Give the entry a description.") : nil
    }
    var amountError: String? { amount == nil ? String(localized: "Enter an amount above zero.") : nil }
    var accountsError: String? {
        kind == .transfer && (account == nil || account == toAccount) ? String(localized: "Choose two different accounts.") : nil
    }
    var endError: String? {
        if let end = endDay, end < day { return String(localized: "The end date is before the start.") }
        return nil
    }
    var isValid: Bool { summaryError == nil && amountError == nil && accountsError == nil && endError == nil }

    /// "12 payments of CHF 110 until 31 Dec 2027" or "Every month from 15 Jan 2027".
    var scheduleLine: String? {
        guard recurrence.isRecurring else { return nil }
        let start = Formats.date(day)
        let every: String = switch recurrence {
        case .monthly: String(localized: "Every month from \(start)")
        case .quarterly: String(localized: "Every quarter from \(start)")
        default: String(localized: "Every year from \(start)")
        }
        guard let end = endDay, end >= day else { return every }
        let count = Schedule.regularDates(
            EntryRecord(id: 0, amount: 1, kind: kind, recurrence: recurrence, date: day, endDate: end), from: day, to: end).count
        let amount = self.amount.map { Money.text($0) } ?? "–"
        return String(localized: "\(count) payments of \(amount) until \(Formats.date(end))")
    }

    init() {}

    init(entry: Entry) {
        editing = entry.persistentModelID
        kind = entry.kind
        account = entry.account?.persistentModelID
        toAccount = entry.toAccount?.persistentModelID
        summary = entry.summary
        amountText = Money.number(entry.amount)
        member = entry.member?.persistentModelID
        category = entry.category
        recurrence = entry.recurrence
        date = entry.date.date()
        hasEnd = entry.endDate != nil
        endDate = (entry.endDate ?? entry.date).date()
    }
}

/// What the Add Account / Edit Account sheet holds.
struct AccountDraft: Equatable, Identifiable {
    var id = UUID()
    var editing: PersistentIdentifier?
    /// Opened from Settings, so the sheet belongs to the Settings window.
    var inSettings = false
    var name = ""
    var kind: AccountKind = .current
    var iban = ""
    var balanceText = ""
    var overdraftText = ""
    var showErrors = false

    var nameError: String? {
        name.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Give the account a name.") : nil
    }
    /// A warning only: the account can be saved with an IBAN that fails the check.
    var ibanWarning: String? {
        !iban.isEmpty && !Iban.isValid(iban) ? String(localized: "This IBAN isn’t valid. Check the last digits.") : nil
    }
    var balance: Decimal? { balanceText.isEmpty ? 0 : Money.parse(balanceText) }
    var balanceError: String? { balance == nil ? String(localized: "Enter an amount, like 1'234.50.") : nil }
    var overdraft: Decimal? { overdraftText.isEmpty ? 0 : Money.parse(overdraftText) }
    var overdraftError: String? { overdraft == nil ? String(localized: "Enter an amount, like 1'234.50.") : nil }
    var isValid: Bool { nameError == nil && balanceError == nil && overdraftError == nil }
}

/// A short message at the bottom of the window, with Undo for 12 seconds.
struct Notice: Identifiable {
    let id = UUID()
    let text: String
    var undo: (() -> Void)?
}

/// The one way money and dates are written.
enum Formats {
    /// Applies `^[3 day](inflect: true)` grammar agreement; `String(localized:)` leaves the markup as it is.
    static func inflected(_ text: AttributedString) -> String { String(text.characters) }

    static func date(_ day: Day) -> String {
        day.date().formatted(.dateTime.day().month(.abbreviated).year())
    }

    /// "Jan 2026".
    static func monthYear(_ day: Day) -> String {
        day.date().formatted(.dateTime.month(.abbreviated).year())
    }

    static func monthName(_ day: Day) -> String {
        day.date().formatted(.dateTime.month(.wide))
    }
}

nonisolated extension AccountKind {
    var title: String {
        switch self {
        case .current: String(localized: "Current Account")
        case .savings: String(localized: "Savings Account")
        case .creditCard: String(localized: "Credit Card")
        case .cash: String(localized: "Cash")
        }
    }

    var symbol: String {
        switch self {
        case .current: "building.columns"
        case .savings: "banknote"
        case .creditCard: "creditcard"
        case .cash: "dollarsign.circle"
        }
    }
}

nonisolated extension EntryKind {
    var title: String {
        switch self {
        case .expense: String(localized: "Expense")
        case .income: String(localized: "Income")
        case .transfer: String(localized: "Transfer")
        }
    }
}

nonisolated extension Recurrence {
    var title: String {
        switch self {
        case .oneTime: String(localized: "One-Time")
        case .monthly: String(localized: "Monthly")
        case .quarterly: String(localized: "Quarterly")
        case .yearly: String(localized: "Yearly")
        }
    }

    /// After an amount: "/ mo".
    var per: String {
        switch self {
        case .oneTime: ""
        case .monthly: String(localized: "/ mo")
        case .quarterly: String(localized: "/ qtr")
        case .yearly: String(localized: "/ yr")
        }
    }
}
