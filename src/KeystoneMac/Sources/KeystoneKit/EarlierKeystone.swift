import Foundation
import SQLite3

/// Reads the earlier (.NET) Keystone's database: ~/Library/Application Support/Keystone/keystone.db.
/// It works on a copy in a temporary folder, opened read-only, so the earlier app's files are never changed.
/// It reads members, accounts, entries with their changed times, debts with their extra payments, and the financial year.
public struct EarlierKeystone: Sendable {
    public struct Member: Sendable, Hashable {
        public var id: Int
        public var name: String
        public var birthDate: Day?
    }

    public struct Account: Sendable, Hashable {
        public var id: Int
        public var name: String
        public var kind: AccountKind
        public var iban: String
        public var openingBalance: Decimal
        public var overdraftLimit: Decimal
    }

    /// A debt as the earlier app kept it: owed on `start`, a monthly payment (0 for all at once) from `firstPayment`.
    public struct Debt: Sendable, Hashable {
        public var id: Int
        public var name: String
        public var balance: Decimal
        public var start: Day
        public var yearlyRate: Decimal
        public var monthlyPayment: Decimal
        public var firstPayment: Day
        public var interestOnly: Bool
        public var order: Int
        /// Paid on top of the plan; negative when more was borrowed.
        public var payments: [Payment]
    }

    public struct Payment: Sendable, Hashable {
        public var date: Day
        public var amount: Decimal
    }

    public var members: [Member] = []
    public var accounts: [Account] = []
    public var entries: [EntryRecord] = []
    public var debts: [Debt] = []
    /// External ids (bank references) by entry id, so a statement is never imported twice (S-048).
    public var bankReferences: [Int: String] = [:]
    public var financialYearStartMonth = 1
    /// The other areas' tables, row by row (see EarlierKeystone+Tables.swift).
    public var tables: [String: [EarlierRow]] = [:]

    public enum Failure: Error, Equatable {
        case notFound
        case unreadable(String)
    }

    /// Where the earlier app keeps its database.
    public static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "Keystone/keystone.db")
    }

    /// What was found, for the "Bring In Your Data?" sheet.
    public var summary: (members: Int, accounts: Int, entries: Int) { (members.count, accounts.count, entries.count) }

    public static func read(from url: URL) throws -> EarlierKeystone {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { throw Failure.notFound }
        // Copy the database with its write-ahead log, so data the earlier app hasn't checkpointed yet comes along.
        let folder = fm.temporaryDirectory.appending(path: "earlier-keystone-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: folder) }
        let copy = folder.appending(path: "keystone.db")
        try fm.copyItem(at: url, to: copy)
        for suffix in ["-wal", "-shm"] {
            let side = URL(fileURLWithPath: url.path + suffix)
            if fm.fileExists(atPath: side.path) { try fm.copyItem(at: side, to: URL(fileURLWithPath: copy.path + suffix)) }
        }

        var db: OpaquePointer?
        guard sqlite3_open_v2(copy.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let db else {
            throw Failure.unreadable("The database could not be opened.")
        }
        defer { sqlite3_close(db) }
        let reader = EarlierReader(db: db)
        var result = EarlierKeystone()

        result.members = try reader.rows("SELECT Id, Name, BirthDate FROM People ORDER BY Id") { row in
            Member(id: row.int(0), name: row.text(1), birthDate: row.optionalText(2).flatMap(Day.init(iso:)))
        }
        result.accounts = try reader.rows("SELECT Id, Name, Kind, Iban, OpeningBalance, OverdraftLimit FROM BankAccounts ORDER BY Id") { row in
            Account(id: row.int(0), name: row.text(1), kind: accountKind(row.text(2)), iban: row.text(3),
                    openingBalance: row.decimal(4), overdraftLimit: row.decimal(5))
        }
        var changes: [Int: [Day: Decimal?]] = [:]
        try reader.each("SELECT TransactionId, Date, Amount FROM EntryChanges") { row in
            guard let date = Day(iso: row.text(1)) else { return }
            changes[row.int(0), default: [:]][date] = row.optionalText(2).flatMap { Decimal(string: $0, locale: posix) }
        }
        try reader.each("""
            SELECT Id, Description, Category, Amount, Type, Recurrence, Date, EndDate, AccountId, ToAccountId, PersonId, ExternalId
            FROM Transactions ORDER BY Id
            """) { row in
            guard let date = Day(iso: row.text(6)) else { return }
            let id = row.int(0)
            result.entries.append(EntryRecord(
                id: id, description: row.text(1), category: row.text(2), amount: row.decimal(3),
                kind: entryKind(row.text(4)), recurrence: recurrence(row.text(5)), date: date,
                endDate: row.optionalText(7).flatMap(Day.init(iso:)), accountID: row.optionalInt(8),
                toAccountID: row.optionalInt(9), memberID: row.optionalInt(10), changes: changes[id] ?? [:]))
            if let reference = row.optionalText(11), !reference.isEmpty { result.bankReferences[id] = reference }
        }
        var payments: [Int: [Payment]] = [:]
        try reader.each("SELECT DebtId, Date, Amount FROM DebtPayments ORDER BY Id") { row in
            guard let date = Day(iso: row.text(1)) else { return }
            payments[row.int(0), default: []].append(Payment(date: date, amount: row.decimal(2)))
        }
        try reader.each("""
            SELECT Id, Name, Balance, StartDate, AnnualInterestRate, MonthlyPayment, FirstPaymentDate, IsInterestOnly, SortOrder
            FROM Debts ORDER BY SortOrder, Id
            """) { row in
            guard let start = Day(iso: row.text(3)) else { return }
            let first = Day(iso: row.text(6)) ?? start
            result.debts.append(Debt(id: row.int(0), name: row.text(1), balance: row.decimal(2), start: start,
                                     yearlyRate: row.decimal(4), monthlyPayment: row.decimal(5), firstPayment: first,
                                     interestOnly: row.int(7) != 0, order: row.int(8), payments: payments[row.int(0)] ?? []))
        }
        try reader.each("SELECT FinancialYearStartMonth FROM Settings LIMIT 1") { row in
            result.financialYearStartMonth = min(max(row.int(0), 1), 12)
        }
        result.tables = reader.tables(EarlierKeystone.otherTables)
        return result
    }

    private static let posix = Locale(identifier: "en_US_POSIX")

    static func accountKind(_ name: String) -> AccountKind {
        switch name {
        case "Savings": .savings
        case "CreditCard": .creditCard
        case "Cash": .cash
        default: .current
        }
    }

    static func entryKind(_ name: String) -> EntryKind {
        switch name {
        case "Income": .income
        case "Transfer": .transfer
        default: .expense
        }
    }

    public static func recurrence(_ name: String) -> Recurrence {
        switch name {
        case "Monthly": .monthly
        case "Quarterly": .quarterly
        case "Yearly": .yearly
        default: .oneTime
        }
    }
}

/// A small read-only SQLite helper.
struct EarlierReader {
    let db: OpaquePointer

    struct Row {
        let statement: OpaquePointer
        func isNull(_ i: Int32) -> Bool { sqlite3_column_type(statement, i) == SQLITE_NULL }
        func int(_ i: Int32) -> Int { Int(sqlite3_column_int64(statement, i)) }
        func optionalInt(_ i: Int32) -> Int? { isNull(i) ? nil : int(i) }
        func text(_ i: Int32) -> String { sqlite3_column_text(statement, i).map { String(cString: $0) } ?? "" }
        func optionalText(_ i: Int32) -> String? { isNull(i) ? nil : text(i) }
        /// EF Core stores decimals as text ("7200.0").
        func decimal(_ i: Int32) -> Decimal { Decimal(string: text(i), locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
    }

    func each(_ sql: String, _ body: (Row) throws -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw EarlierKeystone.Failure.unreadable(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw EarlierKeystone.Failure.unreadable(String(cString: sqlite3_errmsg(db))) }
            try body(Row(statement: statement))
        }
    }

    func rows<T>(_ sql: String, _ make: (Row) throws -> T) throws -> [T] {
        var result: [T] = []
        try each(sql) { result.append(try make($0)) }
        return result
    }
}
