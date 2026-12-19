import Foundation

/// When the household could stop working for good (S-083): the first month its savings reach what is needed and the money it can get at
/// lasts until the pension savings open. In today's francs: the return is after inflation. AHV, when counted, pays part of the spending
/// from 65; the savings cover the years before that without any return, so it errs on the safe side.
public enum EarlyRetirement {
    /// How far ahead it looks.
    static let maxMonths = 60 * 12

    /// Money that can't be touched before a day: pension fund, vested benefits and 3a, from 60.
    public struct Locked: Sendable {
        public var opens: Day
        public var balance: Decimal
        public var perYear: Decimal

        public init(opens: Day, balance: Decimal, perYear: Decimal = 0) {
            self.opens = opens
            self.balance = balance
            self.perYear = perYear
        }
    }

    /// An AHV pension, from 65.
    public struct Pension: Sendable {
        public var starts: Day
        public var perMonth: Decimal

        public init(starts: Day, perMonth: Decimal) {
            self.starts = starts
            self.perMonth = perMonth
        }
    }

    public struct Input: Sendable {
        public var today: Day
        /// Cash and investments, less debts.
        public var free: Decimal
        /// What is added to it each month; negative when more is spent than earned.
        public var freePerMonth: Decimal
        public var locked: [Locked]
        public var pensions: [Pension]
        /// Spending once nobody works, in today's francs.
        public var spendingPerMonth: Decimal
        /// Percent a year, after inflation.
        public var yearlyReturn: Double
        /// Percent of the savings spent each year once stopped.
        public var withdrawal: Double

        public init(today: Day, free: Decimal, freePerMonth: Decimal, locked: [Locked] = [], pensions: [Pension] = [], spendingPerMonth: Decimal,
                    yearlyReturn: Double, withdrawal: Double) {
            self.today = today
            self.free = free
            self.freePerMonth = freePerMonth
            self.locked = locked
            self.pensions = pensions
            self.spendingPerMonth = spendingPerMonth
            self.yearlyReturn = yearlyReturn
            self.withdrawal = withdrawal
        }

        /// The same with other spending, now and later, more earned, and another return.
        public func trying(_ trial: Trial, spendPercent: Int) -> Input {
            var input = self
            input.freePerMonth += trial.earnMore + trial.spendLess
            input.spendingPerMonth = max(0, spendingPerMonth - trial.spendLess * Decimal(spendPercent) / 100)
            input.yearlyReturn += trial.returnChange
            return input
        }
    }

    /// Changes tried on the page, a month. Spending less counts twice: more is saved, and less is needed.
    public struct Trial: Sendable, Equatable {
        public var spendLess: Decimal = 0
        public var earnMore: Decimal = 0
        public var returnChange: Double = 0

        public init(spendLess: Decimal = 0, earnMore: Decimal = 0, returnChange: Double = 0) {
            self.spendLess = spendLess
            self.earnMore = earnMore
            self.returnChange = returnChange
        }

        public var isEmpty: Bool { self == Trial() }
    }

    public struct Point: Sendable, Equatable {
        public let date: Day
        public let total: Decimal
        /// What it would take to stop on that day; less as AHV comes closer.
        public let needed: Decimal

        public init(date: Day, total: Decimal, needed: Decimal = 0) {
            self.date = date
            self.total = total
            self.needed = needed
        }
    }

    public struct Result: Sendable {
        /// What has to be there on the day to stop; without one, today.
        public let target: Decimal
        public let free: Decimal
        public let locked: Decimal
        /// The first month to stop in; nil when it isn't reached within 60 years or there is no spending to plan for.
        public let date: Day?
        /// When the savings reach the target; earlier than `date` when too much of them is still locked.
        public let targetDate: Day?
        /// The savings month by month while still working, from today.
        public let points: [Point]

        public var total: Decimal { free + locked }
        public var share: Double { target > 0 ? min(1, max(0, (total / target).double)) : date == nil ? 0 : 1 }
        public var waitsForPensions: Bool { targetDate != nil && targetDate != date }
    }

    public static func plan(_ input: Input) -> Result {
        let spending = input.spendingPerMonth.double
        let pensions = input.pensions.map { (starts: max(0, monthsUntil($0.starts, from: input.today)), perMonth: $0.perMonth.double) }
        let plansAnything = spending > 0 && input.withdrawal > 0
        /// Savings for what AHV never pays, and for what it doesn't pay yet; never more than without AHV.
        func needed(_ month: Int) -> Double {
            guard plansAnything else { return 0 }
            func savings(for perMonth: Double) -> Double { perMonth * 12 / (input.withdrawal / 100) }
            let later = max(0, spending - pensions.reduce(0) { $0 + $1.perMonth })
            let until = pensions.reduce(0) { $0 + $1.perMonth * Double(max(0, $1.starts - month)) }
            return min(savings(for: spending), savings(for: later) + until)
        }
        let growth = monthlyGrowth(input.yearlyReturn)
        let opens = input.locked.map { max(0, monthsUntil($0.opens, from: input.today)) }
        var free = input.free.double
        var pots = input.locked.map(\.balance.double)
        var date: Day?, targetDate: Day?
        var points: [Point] = []
        for month in 0...maxMonths {
            let day = month == 0 ? input.today : input.today.monthStart.adding(months: month)
            let total = free + pots.reduce(0, +)
            let target = needed(month)
            points.append(Point(date: day, total: Decimal(total).cents, needed: Decimal(target).cents))
            if plansAnything, total >= target {
                if targetDate == nil { targetDate = day }
                if date == nil, lasts(free: free, pots: pots, opens: opens, from: month, spending: spending, growth: growth) {
                    date = day
                }
            }
            free = (free > 0 ? free * growth : free) + input.freePerMonth.double
            for index in pots.indices { pots[index] = pots[index] * growth + input.locked[index].perYear.double / 12 }
        }
        let openToday = zip(input.locked, opens).filter { $0.1 == 0 }.reduce(Decimal(0)) { $0 + $1.0.balance }
        let target = points.first { $0.date == date }?.needed ?? points[0].needed
        return Result(target: target, free: input.free + openToday,
                      locked: input.locked.reduce(0) { $0 + $1.balance } - openToday,
                      date: date, targetDate: targetDate, points: points)
    }

    /// Whether the money at hand pays every month from `start` until the last pension savings open.
    private static func lasts(free: Double, pots: [Double], opens: [Int], from start: Int, spending: Double, growth: Double) -> Bool {
        var free = free, pots = pots
        guard let last = opens.max(), last > start else { return true }
        for month in start...last {
            for index in pots.indices where opens[index] <= month {
                free += pots[index]
                pots[index] = 0
            }
            if month == last { break }
            free -= spending
            if free < 0 { return false }
            free *= growth
            for index in pots.indices { pots[index] *= growth }
        }
        return true
    }

    /// What more to save each month to stop by a day, in whole tens; 0 when already on course, nil when CHF 100'000 isn't enough.
    public static func savingNeeded(_ input: Input, by goal: Day) -> Decimal? {
        func reaches(_ extra: Int) -> Bool {
            var more = input
            more.freePerMonth += Decimal(extra * 10)
            return plan(more).date.map { $0 <= goal } ?? false
        }
        if reaches(0) { return 0 }
        var low = 0, high = 10_000
        guard reaches(high) else { return nil }
        while high - low > 1 {
            let middle = (low + high) / 2
            if reaches(middle) { high = middle } else { low = middle }
        }
        return Decimal(high * 10)
    }

    static func monthlyGrowth(_ yearlyPercent: Double) -> Double { pow(1 + yearlyPercent / 100, 1 / 12) }

    /// Whole months until a day has come: opening mid-month counts from the next month.
    static func monthsUntil(_ day: Day, from today: Day) -> Int {
        if day <= today { return 0 }
        return Day.monthsBetween(today.monthStart, day.monthStart) + (day.day > 1 ? 1 : 0)
    }

    // MARK: Month by month

    /// What was put aside in one month. Payments into 3a are saving, not spending.
    public struct MonthSaved: Sendable, Equatable, Identifiable {
        public let start: Day
        public let income: Decimal
        public let saved: Decimal
        public var id: Day { start }
        /// Share of the income kept; nil without income.
        public var rate: Double? { income > 0 ? (saved / income).double : nil }
    }

    /// The last complete months, oldest first, starting with the first one that has entries.
    public static func monthsSaved(_ entries: [EntryRecord], today: Day, count: Int = 12) -> [MonthSaved] {
        let end = today.monthStart.adding(days: -1)
        let times = Schedule.expand(entries.filter { !$0.isTransfer && !$0.isBorrowing }, from: today.monthStart.adding(months: -count), to: end)
        let months = (1...count).reversed().map { today.monthStart.adding(months: -$0) }.map { month in
            let own = times.filter { $0.date.monthStart == month }
            let income = own.filter(\.entry.isIncome).reduce(Decimal(0)) { $0 + $1.amount }
            let spent = own.filter { !$0.entry.isIncome && $0.entry.category != SwissPension.pillar3aCategory }.reduce(Decimal(0)) { $0 + $1.amount }
            return MonthSaved(start: month, income: income, saved: income - spent)
        }
        return Array(months.drop { $0.income == 0 && $0.saved == 0 })
    }

    /// The share of income kept over all the months together.
    public static func rate(_ months: [MonthSaved]) -> Double? {
        let income = months.reduce(Decimal(0)) { $0 + $1.income }
        return income > 0 ? (months.reduce(Decimal(0)) { $0 + $1.saved } / income).double : nil
    }
}
