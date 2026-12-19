import Foundation

/// One financial year month by month and where the money went (S-033). A port of the earlier FinancialYearReport.
public struct YearReport: Sendable {
    public struct Month: Sendable, Equatable, Identifiable {
        public let start: Day
        public let income: Decimal
        /// Spending booked up to today.
        public let expenses: Decimal
        /// Spending still planned after today.
        public let planned: Decimal
        public var id: Day { start }
        public var allExpenses: Decimal { expenses + planned }
    }

    public struct Category: Sendable, Equatable, Identifiable {
        public let name: String
        public let amount: Decimal
        /// 0…1 of all spending.
        public let share: Double
        public var id: String { name }

        /// Spending per category, the most first.
        static func sums(of occurrences: [Occurrence]) -> [Category] {
            let spending = occurrences.filter { !$0.entry.isIncome }
            let total = spending.reduce(Decimal(0)) { $0 + $1.amount }
            var sums: [String: Decimal] = [:]
            for occurrence in spending { sums[YearReport.category(of: occurrence), default: 0] += occurrence.amount }
            return sums
                .map { Category(name: $0.key, amount: $0.value, share: total == 0 ? 0 : ($0.value / total).double) }
                .sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }
        }
    }

    public let start: Day
    public let months: [Month]
    public let categories: [Category]
    /// Every time an entry falls in the year, for the CSV export.
    public let occurrences: [Occurrence]

    public var end: Day { start.adding(years: 1).adding(days: -1) }
    public var income: Decimal { months.reduce(0) { $0 + $1.income } }
    public var expenses: Decimal { months.reduce(0) { $0 + $1.allExpenses } }
    public var planned: Decimal { months.reduce(0) { $0 + $1.planned } }
    public var net: Decimal { income - expenses }

    public static let uncategorized = "Uncategorized"

    static func category(of occurrence: Occurrence) -> String {
        let name = occurrence.entry.category.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? uncategorized : name
    }

    /// Transfers and borrowed money are neither earned nor spent. Times after `today` count as planned.
    public static func build(_ entries: [EntryRecord], startYear: Int, startMonth: Int, today: Day) -> YearReport {
        let start = Day(startYear, startMonth, 1)
        let end = start.adding(years: 1).adding(days: -1)
        let occurrences = Schedule.expand(entries.filter { !$0.isTransfer && !$0.isBorrowing }, from: start, to: end)
            .sorted { ($0.date, $0.entry.id) < ($1.date, $1.entry.id) }
        let months = (0..<12).map { offset in
            let month = start.adding(months: offset)
            let inMonth = occurrences.filter { $0.date.year == month.year && $0.date.month == month.month }
            let spent = inMonth.filter { !$0.entry.isIncome }
            return Month(start: month,
                         income: inMonth.filter(\.entry.isIncome).reduce(0) { $0 + $1.amount },
                         expenses: spent.filter { $0.date <= today }.reduce(0) { $0 + $1.amount },
                         planned: spent.filter { $0.date > today }.reduce(0) { $0 + $1.amount })
        }
        let categories = Category.sums(of: occurrences)
        return YearReport(start: start, months: months, categories: categories, occurrences: occurrences)
    }
}

/// CSV that opens straight in Excel and Numbers with Swiss settings: semicolons between fields, a byte order mark
/// so umlauts show, and amounts as 1234.50.
public enum Csv {
    public static let separator: Character = ";"

    public static func build(header: [String], rows: [[String]]) -> String {
        ([header] + rows).map(line).map { $0 + "\r\n" }.joined()
    }

    /// The file's bytes, with the UTF-8 byte order mark first.
    public static func data(header: [String], rows: [[String]]) -> Data {
        Data([0xEF, 0xBB, 0xBF]) + Data(build(header: header, rows: rows).utf8)
    }

    public static func line(_ fields: [String]) -> String { fields.map(field).joined(separator: String(separator)) }

    /// Quotes a field when it holds a separator, quote or line break.
    public static func field(_ value: String) -> String {
        value.contains(where: { $0 == separator || $0 == "\"" || $0 == "\n" || $0 == "\r" })
            ? "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            : value
    }

    public static func amount(_ value: Decimal) -> String {
        var value = value, rounded = Decimal()
        NSDecimalRound(&rounded, &value, 2, .plain)
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = false
        return formatter.string(from: rounded as NSDecimalNumber) ?? "0.00"
    }

    public static func date(_ day: Day) -> String { day.iso }
}
