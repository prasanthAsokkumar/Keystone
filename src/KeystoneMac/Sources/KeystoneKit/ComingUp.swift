import Foundation

/// One line of "Coming up" on the Overview (S-040): a payment, appointment, bill, deadline or date in the next weeks.
public struct ComingUpItem: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable { case payment, appointment, bill, deadline, date }

    public var kind: Kind
    public var day: Day
    public var title: String
    public var detail: String
    /// Signed: income positive, spending negative; nil for things without money.
    public var amount: Decimal?
    /// "19:00" or "All day" for appointments; sorts the day.
    public var time: String?

    public init(kind: Kind, day: Day, title: String, detail: String = "", amount: Decimal? = nil, time: String? = nil) {
        self.kind = kind
        self.day = day
        self.title = title
        self.detail = detail
        self.amount = amount
        self.time = time
    }
}

public enum ComingUp {
    /// Three weeks: far enough to plan the next pay cycle, near enough to stay short.
    public static let days = 21

    /// From tomorrow to `days` ahead (today's things are in This Week and Needs Your Attention), by day and time.
    public static func arrange(_ items: [ComingUpItem], today: Day) -> [ComingUpItem] {
        let last = today.adding(days: days)
        let order = ComingUpItem.Kind.allCases
        return items.filter { $0.day > today && $0.day <= last }.enumerated().sorted { a, b in
            let x = a.element, y = b.element
            if x.day != y.day { return x.day < y.day }
            if (x.time ?? "~") != (y.time ?? "~") { return (x.time ?? "~") < (y.time ?? "~") }
            let kx = order.firstIndex(of: x.kind)!, ky = order.firstIndex(of: y.kind)!
            return kx != ky ? kx < ky : (x.title, a.offset) < (y.title, b.offset)
        }.map(\.element)
    }

    /// The money the list moves: what comes in and what goes out.
    public static func totals(_ items: [ComingUpItem]) -> (income: Decimal, spending: Decimal) {
        items.reduce((Decimal(0), Decimal(0))) { sum, item in
            guard let amount = item.amount else { return sum }
            return amount >= 0 ? (sum.0 + amount, sum.1) : (sum.0, sum.1 - amount)
        }
    }
}
