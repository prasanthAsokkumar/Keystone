import Foundation
import SwiftData
import KeystoneKit

/// The household's money as KeystoneKit sees it: plain records with numeric ids, built from the stored models.
/// Rebuilt whenever the data changes; every figure on screen comes from here.
@MainActor
struct Ledger {
    let accounts: [Account]
    let entries: [Entry]
    private(set) var records: [EntryRecord]
    let accountRecords: [AccountRecord]
    let today: Day
    let financialYearStartMonth: Int
    private let accountIDs: [PersistentIdentifier: Int]

    /// Debts' payments (S-023) join the entries as one-time records, so they count in balances and the runway.
    init(accounts: [Account], entries: [Entry], debts: [Debt] = [], hidesDebtNames: Bool = false, today: Day = .today,
         financialYearStartMonth: Int = 1) {
        let accounts = accounts.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }
        var ids: [PersistentIdentifier: Int] = [:]
        for (index, account) in accounts.enumerated() { ids[account.persistentModelID] = index + 1 }
        self.accounts = accounts
        self.entries = entries
        self.accountIDs = ids
        self.today = today
        self.financialYearStartMonth = financialYearStartMonth
        accountRecords = accounts.enumerated().map { index, account in
            AccountRecord(id: index + 1, openingBalance: account.openingBalance, overdraftLimit: account.overdraftLimit)
        }
        records = entries.enumerated().map { index, entry in
            EntryRecord(id: index, description: entry.summary, category: entry.category, amount: entry.amount,
                        kind: entry.kind, recurrence: entry.recurrence, date: entry.date, endDate: entry.endDate,
                        accountID: entry.account.flatMap { ids[$0.persistentModelID] },
                        toAccountID: entry.toAccount.flatMap { ids[$0.persistentModelID] },
                        changes: Dictionary(entry.changes.map { ($0.date, $0.amount) }, uniquingKeysWith: { a, _ in a }))
        }
        var next = records.count
        let hiddenNames = hidesDebtNames ? debts.hiddenNames : [:]
        for debt in debts.sorted(by: { $0.createdAt < $1.createdAt }) {
            let generated = debt.plan.records(firstID: next, accountID: debt.account.flatMap { ids[$0.persistentModelID] },
                                              name: hiddenNames[debt.persistentModelID])
            records += generated
            next += generated.count
        }
    }

    /// The first account: where entries without an account belong.
    var mainAccountID: Int? { accountRecords.first?.id }

    func record(of account: Account) -> AccountRecord? {
        accountIDs[account.persistentModelID].map { accountRecords[$0 - 1] }
    }

    func balance(of account: Account, on day: Day? = nil) -> Decimal {
        guard let record = record(of: account) else { return account.openingBalance }
        return Balances.balance(of: record, entries: records, on: day ?? today, mainAccountID: mainAccountID)
    }

    /// The opening balance that makes `account` hold `bankBalance` today.
    func openingBalance(matching bankBalance: Decimal, for account: Account) -> Decimal {
        guard let record = record(of: account) else { return bankBalance }
        return Balances.openingBalance(matching: bankBalance, for: record, entries: records, on: today, mainAccountID: mainAccountID)
    }

    var cashToday: Decimal { accounts.reduce(0) { $0 + balance(of: $1) } }
    var totalOverdraft: Decimal { accounts.reduce(0) { $0 + $1.overdraftLimit } }

    var summary: RunwaySummary {
        Runway.calculate(startingBalance: accountRecords.reduce(0) { $0 + $1.openingBalance }, entries: records,
                         today: today, financialYearStartMonth: financialYearStartMonth)
    }

    /// The runway as it would be with what-if changes (S-059); the real entries stay as they are.
    func summary(with changes: [ScenarioChange]) -> RunwaySummary {
        let index = Dictionary(entries.enumerated().map { ($1.uuid.uuidString, $0) }, uniquingKeysWith: { a, _ in a })
        return Runway.calculate(startingBalance: accountRecords.reduce(0) { $0 + $1.openingBalance },
                                entries: Scenario.apply(records, changes: changes) { index[$0] },
                                today: today, financialYearStartMonth: financialYearStartMonth)
    }

    /// When the money would run out counting the overdraft too, or nil when the overdraft covers the gap.
    var zeroCashWithOverdraft: Day? {
        Runway.calculate(startingBalance: accountRecords.reduce(0) { $0 + $1.openingBalance } + totalOverdraft,
                         entries: records, today: today, financialYearStartMonth: financialYearStartMonth).zeroCashDate
    }

    var thisMonth: (income: Decimal, spending: Decimal, toCome: Decimal) { MonthFigures.of(records, today: today) }
}

extension Entry {
    /// This entry alone as KeystoneKit sees it, to expand its times (account ids don't matter here).
    func record(id: Int = 0) -> EntryRecord {
        EntryRecord(id: id, description: summary, category: category, amount: amount, kind: kind, recurrence: recurrence,
                    date: date, endDate: endDate, changes: Dictionary(changes.map { ($0.date, $0.amount) }, uniquingKeysWith: { a, _ in a }))
    }

    /// What this entry adds up to between two days, each time with its own amount.
    func total(from: Day, to: Day) -> Decimal {
        Schedule.expand([record()], from: from, to: to).reduce(Decimal(0)) { $0 + $1.amount }
    }
}
