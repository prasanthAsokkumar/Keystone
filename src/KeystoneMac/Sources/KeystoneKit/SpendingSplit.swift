import Foundation

/// The times the pie on the Overview can show (S-086). What is only planned isn't spent yet, so all end today at the latest.
public enum SpendingPeriod: String, CaseIterable, Sendable {
    case thisMonth, lastMonth, year

    public func days(today: Day) -> (from: Day, to: Day) {
        switch self {
        case .thisMonth: (today.monthStart, today)
        case .lastMonth: (today.monthStart.adding(months: -1), today.monthStart.adding(days: -1))
        case .year: (today.adding(years: -1).adding(days: 1), today)
        }
    }
}

/// Spending per category as slices of a pie (S-086). A category keeps its color from one period to the next: the colors
/// are numbered, and go to the categories in the order of a ranking.
public struct SpendingSplit: Sendable, Equatable {
    public struct Slice: Sendable, Equatable, Identifiable {
        /// The category; nil for the small ones together.
        public let name: String?
        public let amount: Decimal
        public let share: Double
        /// Which color, from 0; nil for the small ones together.
        public let color: Int?
        /// What is in the small ones together.
        public let parts: [YearReport.Category]
        public var id: String { name ?? "" }
        /// What it is made of: itself, or the small ones.
        public var categories: [YearReport.Category] {
            name.map { [YearReport.Category(name: $0, amount: amount, share: share)] } ?? parts
        }
    }

    /// As many colors as can be told apart side by side.
    public static let colors = 8

    /// The most first, the small ones together last.
    public let slices: [Slice]
    public let total: Decimal

    /// Around the pie by color number: neighbours then differ enough for color-blind eyes too.
    public var around: [Slice] { slices.sorted { ($0.color ?? Self.colors) < ($1.color ?? Self.colors) } }

    /// More than 8 categories: the 7 biggest, and the rest together. `ranking` is every category, the most important first.
    public init(_ categories: [YearReport.Category], ranking: [String] = []) {
        let spent = categories.filter { $0.amount > 0 }
        let shown = spent.count <= Self.colors ? spent : Array(spent.prefix(Self.colors - 1))
        let rest = Array(spent.dropFirst(shown.count))
        let names = Set(shown.map(\.name))
        var color: [String: Int] = [:]
        for (index, name) in ranking.prefix(Self.colors).enumerated() where names.contains(name) { color[name] = index }
        var free = (0..<Self.colors).filter { !color.values.contains($0) }
        for category in shown where color[category.name] == nil { color[category.name] = free.removeFirst() }
        var slices = shown.map { Slice(name: $0.name, amount: $0.amount, share: $0.share, color: color[$0.name], parts: []) }
        if !rest.isEmpty {
            slices.append(Slice(name: nil, amount: rest.reduce(0) { $0 + $1.amount }, share: rest.reduce(0) { $0 + $1.share }, color: nil, parts: rest))
        }
        self.slices = slices
        total = spent.reduce(0) { $0 + $1.amount }
    }

    /// The slice at an angle, 0…1 clockwise from the top.
    public func slice(at turn: Double) -> Slice? {
        var end = 0.0
        return around.first { slice in end += slice.share; return turn < end } ?? around.last
    }

    /// Spending between two days; transfers and borrowed money are neither earned nor spent.
    public static func categories(_ entries: [EntryRecord], from: Day, to: Day) -> [YearReport.Category] {
        YearReport.Category.sums(of: spending(entries, from: from, to: to))
    }

    /// Something paid, once or several times.
    public struct Payment: Sendable, Equatable {
        public let name: String
        public let times: Int
        public let amount: Decimal
        /// The only or the latest time.
        public let last: Day
    }

    /// What was paid in one category, the same thing paid several times as one line, the most first.
    public static func payments(_ entries: [EntryRecord], in category: String, from: Day, to: Day) -> [Payment] {
        Dictionary(grouping: spending(entries, from: from, to: to).filter { YearReport.category(of: $0) == category }, by: \.entry.description)
            .map { Payment(name: $0.key, times: $0.value.count, amount: $0.value.reduce(Decimal(0)) { $0 + $1.amount }, last: $0.value.map(\.date).max()!) }
            .sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }
    }

    private static func spending(_ entries: [EntryRecord], from: Day, to: Day) -> [Occurrence] {
        Schedule.expand(entries.filter { !$0.isTransfer && !$0.isBorrowing && !$0.isIncome }, from: from, to: to)
    }
}
