import Foundation

public enum AccountKind: String, Codable, Sendable, CaseIterable {
    case current, savings, creditCard, cash
}

/// An account as the rules see it.
public struct AccountRecord: Sendable, Hashable {
    public var id: Int
    public var openingBalance: Decimal
    public var overdraftLimit: Decimal

    public init(id: Int, openingBalance: Decimal, overdraftLimit: Decimal = 0) {
        self.id = id
        self.openingBalance = openingBalance
        self.overdraftLimit = overdraftLimit
    }
}

public enum Balances {
    /// The account an entry is booked on: its own, or the first account when it has none.
    public static func accountID(of entry: EntryRecord, mainAccountID: Int?) -> Int? {
        entry.accountID ?? mainAccountID
    }

    /// What one time of an entry does to one account. A transfer leaves one account and lands in the other.
    public static func effect(of occurrence: Occurrence, on accountID: Int, mainAccountID: Int?) -> Decimal {
        let entry = occurrence.entry
        var effect: Decimal = 0
        if Self.accountID(of: entry, mainAccountID: mainAccountID) == accountID {
            effect += entry.isTransfer ? -occurrence.amount : occurrence.signedAmount
        }
        if entry.isTransfer, entry.toAccountID == accountID { effect += occurrence.amount }
        return effect
    }

    /// An account's balance at the end of `date`.
    public static func balance(of account: AccountRecord, entries: [EntryRecord], on date: Day, mainAccountID: Int?) -> Decimal {
        let mine = entries.filter { accountID(of: $0, mainAccountID: mainAccountID) == account.id || $0.toAccountID == account.id }
        guard let first = mine.map(\.date).min() else { return account.openingBalance }
        return Schedule.expand(mine, from: first, to: date)
            .reduce(account.openingBalance) { $0 + effect(of: $1, on: account.id, mainAccountID: mainAccountID) }
    }

    /// The opening balance that makes the balance on `date` equal what the bank shows. Entries stay untouched.
    public static func openingBalance(matching bankBalance: Decimal, for account: AccountRecord, entries: [EntryRecord],
                                      on date: Day, mainAccountID: Int?) -> Decimal {
        account.openingBalance + bankBalance - balance(of: account, entries: entries, on: date, mainAccountID: mainAccountID)
    }
}

public enum MonthFigures {
    /// This calendar month's money in and out (transfers left out), and what is still to come after today.
    public static func of(_ entries: [EntryRecord], today: Day) -> (income: Decimal, spending: Decimal, toCome: Decimal) {
        let start = today.monthStart
        let times = Schedule.expand(entries.filter { !$0.isTransfer }, from: start, to: start.adding(months: 1).adding(days: -1))
        let income = times.filter { $0.entry.isIncome }.reduce(Decimal(0)) { $0 + $1.amount }
        let spending = times.filter { !$0.entry.isIncome }.reduce(Decimal(0)) { $0 + $1.amount }
        let toCome = times.filter { $0.date > today }.reduce(Decimal(0)) { $0 + $1.signedAmount }
        return (income, spending, toCome)
    }
}

public enum Iban {
    /// True for a well-formed IBAN with a correct check number (ISO 13616). Spaces are ignored.
    public static func isValid(_ text: String) -> Bool {
        let s = text.uppercased().filter { !$0.isWhitespace }
        guard s.count >= 15, s.count <= 34, s.allSatisfy({ $0.isLetter || $0.isNumber }),
              s.prefix(2).allSatisfy(\.isLetter) else { return false }
        let rearranged = s.dropFirst(4) + s.prefix(4)
        var remainder = 0
        for ch in rearranged {
            let value: Int
            if let digit = ch.wholeNumberValue { value = digit }
            else if let ascii = ch.asciiValue, ch.isLetter { value = Int(ascii) - 55 }
            else { return false }
            for d in String(value) { remainder = (remainder * 10 + d.wholeNumberValue!) % 97 }
        }
        return remainder == 1
    }

    /// "CH93 0076 2011 6238 5295 7": groups of four.
    public static func formatted(_ text: String) -> String {
        let s = text.uppercased().filter { !$0.isWhitespace }
        return stride(from: 0, to: s.count, by: 4).map { i in
            let start = s.index(s.startIndex, offsetBy: i)
            return String(s[start..<(s.index(start, offsetBy: 4, limitedBy: s.endIndex) ?? s.endIndex)])
        }.joined(separator: " ")
    }
}

/// The built-in categories, stored in English (shown translated later, S-055). People can type their own.
public enum Categories {
    public static let expense = ["Rent", "Bills", "Health insurance", "Other insurance", "Groceries", "Transport",
                                 "Subscriptions", "Taxes", "Pillar 3a", "Pension fund buy-in", "Childcare",
                                 "Medical costs", "Donations", "Other"]
    public static let income = ["Salary", "Freelance", "Investments", "Other"]

    /// The built-in list for a kind, then the household's own categories already used, without repeats.
    public static func suggestions(for kind: EntryKind, used: [String]) -> [String] {
        let builtIn = kind == .income ? income : kind == .expense ? expense : []
        var seen = Set<String>()
        return (builtIn + used.sorted()).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// A typed category matched to a built-in one regardless of case, else trimmed as typed.
    public static func normalize(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (expense + income).first { $0.caseInsensitiveCompare(trimmed) == .orderedSame } ?? trimmed
    }
}
