import Foundation
import SQLite3

/// One row of an earlier table, by column name. Missing and NULL columns read as empty, so an older database
/// without a newer column still comes over.
public struct EarlierRow: Sendable, Hashable {
    public var values: [String: String]

    public init(_ values: [String: String]) { self.values = values }

    public func text(_ column: String) -> String { values[column] ?? "" }
    public func optionalText(_ column: String) -> String? { values[column].flatMap { $0.isEmpty ? nil : $0 } }
    public func int(_ column: String) -> Int? { values[column].flatMap { Int($0) } }
    public func bool(_ column: String) -> Bool { int(column).map { $0 != 0 } ?? false }
    /// EF Core stores decimals as text ("7200.0").
    public func decimal(_ column: String) -> Decimal? {
        values[column].flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) }
    }
    public func day(_ column: String) -> Day? { values[column].flatMap(Day.init(iso:)) }
    /// EF Core stores DateTime as local time, "2026-11-22 11:08:40.459144".
    public func date(_ column: String) -> Date? {
        guard let text = values[column], !text.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        for format in ["yyyy-MM-dd HH:mm:ss.SSSSSS", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: String(text.prefix(format.count))) { return date }
        }
        return nil
    }
    /// "08:00:00" as minutes after midnight.
    public func minutes(_ column: String) -> Int? {
        let parts = text(column).split(separator: ":").compactMap { Int($0) }
        return parts.count >= 2 ? parts[0] * 60 + parts[1] : nil
    }
}

extension EarlierKeystone {
    /// The areas beyond members, accounts, entries and debts.
    public static let otherTables = [
        "People", "Insurance", "Contracts", "ImportantDates", "Warranties", "SavingsGoals", "Tasks", "Notes",
        "Assets", "AssetValues", "AssetUnits", "PensionAccounts", "PensionStatements", "Medicines", "Employments",
        "SickLeaves", "Appointments", "Documents", "BillInstalments", "Settings",
    ]

    public func rows(_ table: String) -> [EarlierRow] { tables[table] ?? [] }

    /// The earlier app's enum names ("HealthBasic") as the raw values Keystone stores ("healthBasic").
    public static func rawValue(_ name: String, renamed: [String: String] = [:]) -> String {
        if let renamed = renamed[name] { return renamed }
        guard let first = name.first else { return name }
        return first.lowercased() + name.dropFirst()
    }

    public static let contractKinds = ["TvAndStreaming": "tv", "Subscription": "membership", "Energy": "electricity"]
    public static let dateKinds = ["IdentityCard": "idCard", "CarInspection": "mfk", "TyreChange": "tyres"]
    public static let assetKinds = ["Securities": "fund", "LoanGiven": "moneyLent"]
    /// A document's section: "Insurance", "Taxes", "None" (Documents only) or empty (by its type).
    public static let sections = ["None": "general", "": ""]
}

extension EarlierReader {
    /// Every row of these tables; a table the database doesn't have is left out.
    func tables(_ names: [String]) -> [String: [EarlierRow]] {
        var result: [String: [EarlierRow]] = [:]
        for name in names {
            var rows: [EarlierRow] = []
            do {
                try each("SELECT * FROM \"\(name)\" ORDER BY Id") { row in
                    var values: [String: String] = [:]
                    for i in 0..<sqlite3_column_count(row.statement) where !row.isNull(i) {
                        values[String(cString: sqlite3_column_name(row.statement, i))] = row.text(i)
                    }
                    rows.append(EarlierRow(values))
                }
                result[name] = rows
            } catch {
                continue
            }
        }
        return result
    }
}
