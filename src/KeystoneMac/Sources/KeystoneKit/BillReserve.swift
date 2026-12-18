import Foundation

/// A bill of the next 12 months that doesn't come every month (S-079).
public struct PlannedBill: Equatable, Sendable {
    public var name: String
    public var amount: Decimal
    public var date: Day

    public init(name: String, amount: Decimal, date: Day) {
        self.name = name
        self.amount = amount
        self.date = date
    }
}

/// What to set aside each month so that no big bill comes as a surprise (S-079). The money goes in on the 1st of each
/// month from next month; with `neededToday` there already, it covers every bill on its day.
public struct BillReserve: Equatable, Sendable {
    /// Smaller bills are paid from the month's money.
    public static let minimum: Decimal = 100

    public let bills: [PlannedBill]
    public let total: Decimal
    /// A twelfth of the total, in whole francs.
    public let monthly: Decimal
    /// What has to be there today, because some bills come before enough months have passed.
    public let neededToday: Decimal

    public init(_ bills: [PlannedBill], today: Day) {
        let end = today.adding(months: 12)
        self.bills = bills.filter { $0.amount >= Self.minimum && $0.date <= end }.sorted { $0.date < $1.date }
        total = self.bills.reduce(0) { $0 + $1.amount }
        monthly = GoalProgress.roundUp(total / 12, to: 1)
        var paid = Decimal(0), needed = Decimal(0)
        for bill in self.bills {
            paid += bill.amount
            needed = max(needed, paid - monthly * Decimal(Self.payments(before: bill.date, today: today)))
        }
        neededToday = GoalProgress.roundUp(needed, to: 1)
    }

    /// How many firsts of a month come after today and up to that day. Overdue bills get none.
    static func payments(before day: Day, today: Day) -> Int {
        max(0, (day.year - today.year) * 12 + day.month - today.month)
    }
}
