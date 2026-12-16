import Foundation
import SwiftData
import KeystoneKit

/// One row of an entries table, built from an `Entry` so the table sorts plain values.
nonisolated struct EntryRow: Identifiable, Hashable, Sendable {
    let id: PersistentIdentifier
    let summary: String
    let category: String
    let recurrence: Recurrence
    let kind: EntryKind
    let account: String
    let toAccount: String
    let member: String
    let amount: Decimal
    let date: Day
    let endDate: Day?

    @MainActor init(_ entry: Entry, mainAccount: Account?, showsAccount: Bool = true) {
        id = entry.persistentModelID
        summary = entry.summary
        category = entry.category
        recurrence = entry.recurrence
        kind = entry.kind
        // The accounts are the admin's (S-071).
        account = showsAccount ? (entry.account ?? mainAccount)?.name ?? "" : ""
        toAccount = entry.toAccount?.name ?? ""
        member = entry.member?.name ?? String(localized: "Shared")
        amount = entry.amount
        date = entry.date
        endDate = entry.endDate
    }

    /// Newest first.
    static var defaultSort: [KeyPathComparator<EntryRow>] { [KeyPathComparator(\EntryRow.date, order: .reverse)] }

    /// The table's column titles, by name, for the remembered sort (S-049).
    static var table: TableColumns<EntryRow> {
        TableColumns(columns: [("summary", { KeyPathComparator(\EntryRow.summary, order: $0) }),
                               ("category", { KeyPathComparator(\EntryRow.category, order: $0) }),
                               ("date", { KeyPathComparator(\EntryRow.date, order: $0) }),
                               ("account", { KeyPathComparator(\EntryRow.account, order: $0) }),
                               ("member", { KeyPathComparator(\EntryRow.member, order: $0) }),
                               ("amount", { KeyPathComparator(\EntryRow.amount, order: $0) })],
                     fallback: defaultSort)
    }

    /// "CHF 1'100 / mo", income with "+".
    var amountText: String {
        let money = kind == .income ? Money.signed(amount, cents: true) : Money.text(amount, cents: true)
        return recurrence.isRecurring ? "\(money) \(recurrence.per)" : money
    }

    /// Read by VoiceOver: "Groceries, Food, Monthly, Household Account, Shared, CHF 1'100 a month".
    var spoken: String {
        let parts = kind == .transfer
            ? [summary, recurrence.title, String(localized: "\(account) to \(toAccount)"), amountText]
            : [summary, category, recurrence.title, account, member, amountText]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The filter row of the entries tabs.
struct EntryFilter: Equatable {
    var text = ""
    var member: String?
    var account: String?
    var category: String?
    var recurrence: Recurrence?

    var isActive: Bool { self != EntryFilter() }

    func matches(_ row: EntryRow) -> Bool {
        (text.isEmpty || row.summary.localizedCaseInsensitiveContains(text) || row.category.localizedCaseInsensitiveContains(text))
            && (member == nil || row.member == member)
            && (account == nil || row.account == account || row.toAccount == account)
            && (category == nil || row.category == category)
            && (recurrence == nil || row.recurrence == recurrence)
    }
}

extension TransactionsTab {
    func lists(_ entry: Entry) -> Bool { TransactionsTab.of(kind: entry.kind, recurrence: entry.recurrence) == self }

    /// The headline over a tab: "CHF 11'300 a month coming in".
    func headline(_ entries: [Entry], today: Day) -> String {
        func monthly(_ entry: Entry) -> Decimal {
            entry.recurrence.isRecurring && entry.date <= today && (entry.endDate.map { $0 >= today } ?? true)
                ? entry.amount / Decimal(entry.recurrence.intervalMonths) : 0
        }
        let listed = entries.filter(lists)
        switch self {
        case .income:
            let total = listed.reduce(Decimal(0)) { $0 + monthly($1) }
            return String(localized: "\(Money.text(total)) a month coming in")
        case .expenses:
            let total = listed.filter { $0.date.year == today.year }.reduce(Decimal(0)) { $0 + $1.amount }
            return String(localized: "\(Money.text(total)) one-time in \(String(today.year))")
        case .recurring:
            let total = listed.reduce(Decimal(0)) { $0 + monthly($1) }
            return String(localized: "\(Money.text(total)) a month going out")
        case .transfers:
            let total = listed.reduce(Decimal(0)) { $0 + monthly($1) }
            return String(localized: "\(Money.text(total)) a month moved between accounts")
        case .year:
            return ""
        }
    }

    var newTitle: String {
        switch self {
        case .income: String(localized: "New Income")
        case .expenses: String(localized: "New Expense")
        case .recurring: String(localized: "New Recurring Expense")
        case .transfers: String(localized: "New Transfer")
        case .year: String(localized: "New Entry")
        }
    }

    var emptyTitle: String {
        switch self {
        case .income: String(localized: "No Income")
        case .expenses: String(localized: "No Expenses")
        case .recurring: String(localized: "No Recurring Expenses")
        case .transfers: String(localized: "No Transfers")
        case .year: String(localized: "No Entries")
        }
    }

    var emptyText: String {
        switch self {
        case .income: String(localized: "Add your salary and other money that comes in.")
        case .expenses: String(localized: "Add a purchase, a repair or a bill. Costs that come back go on the Recurring tab.")
        case .recurring: String(localized: "Rent, insurance and subscriptions: costs that come back every month, quarter or year.")
        case .transfers: String(localized: "Money moved between your own accounts. It counts as neither income nor expense.")
        case .year: String(localized: "Income and spending month by month appear here.")
        }
    }

    var symbol: String {
        switch self {
        case .income: "arrow.down.circle"
        case .expenses: "cart"
        case .recurring: "arrow.triangle.2.circlepath"
        case .transfers: "arrow.left.arrow.right"
        case .year: "calendar"
        }
    }
}
