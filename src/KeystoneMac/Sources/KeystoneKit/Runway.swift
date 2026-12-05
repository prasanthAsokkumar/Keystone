import Foundation

public struct BalancePoint: Sendable, Hashable {
    public let date: Day
    public let balance: Decimal
}

/// How long the money lasts and the figures around it. A port of the earlier app's RunwayCalculator.
public struct RunwaySummary: Sendable {
    public var currentBalance: Decimal = 0
    public var recurringMonthlyIncome: Decimal = 0
    public var recurringMonthlyExpenses: Decimal = 0
    public var averageOneTimeIncome: Decimal = 0
    public var averageOneTimeExpenses: Decimal = 0
    public var averageOneTimeNet: Decimal { averageOneTimeIncome - averageOneTimeExpenses }
    /// Months until cash hits zero, or nil when it isn't shrinking.
    public var runwayMonths: Double?
    public var zeroCashDate: Day?
    /// The biggest payment due on the zero-cash day, when a payment is what empties the account.
    public var zeroCashCause: String?
    public var yearAheadIncome: Decimal = 0
    public var yearAheadExpenses: Decimal = 0
    /// Spending in the next 12 months without debt payments.
    public var yearAheadLivingCosts: Decimal = 0
    public var yearStart = Day(2000, 1, 1)
    public var yearEnd = Day(2000, 12, 31)
    public var yearSavedSoFar: Decimal = 0
    public var yearExpectedRest: Decimal = 0
    public var averagingMonths = 0
    public var usedPartialMonth = false
    public var history: [BalancePoint] = []
    public var projection: [BalancePoint] = []

    public init() {}

    public var yearSavings: Decimal { yearSavedSoFar + yearExpectedRest }
    public var livingCostsPerMonth: Decimal { yearAheadLivingCosts / 12 }

    /// Months the cash would pay living costs with no income at all.
    public var monthsWithoutIncome: Double? {
        if currentBalance <= 0 { return 0 }
        return livingCostsPerMonth > 0 ? (currentBalance / livingCostsPerMonth).double : nil
    }

    /// Months of living costs this year's savings would pay for.
    public var yearSavingsMonths: Double? {
        yearSavings <= 0 || livingCostsPerMonth <= 0 ? nil : (yearSavings / livingCostsPerMonth).double
    }

    public enum Status: Sendable { case healthy, watch, critical }

    /// Under 3 months is critical, under 12 worth watching.
    public var status: Status {
        guard let months = runwayMonths else { return .healthy }
        return months < 3 ? .critical : months < 12 ? .watch : .healthy
    }
}

public enum Runway {
    private static let daysPerMonth = Decimal(string: "365.25")! / 12
    private static let sustainableProjectionMonths = 12

    /// - Parameters:
    ///   - startingBalance: cash before the first entry (the accounts' opening balances together).
    ///   - entries: every entry; times after `today` count only toward the projection.
    ///   - lookbackMonths: complete months to average one-time entries over.
    public static func calculate(startingBalance: Decimal, entries: [EntryRecord], today: Day,
                                 lookbackMonths: Int = 12, historyMonths: Int = 12, maxProjectionMonths: Int = 60,
                                 financialYearStartMonth: Int = 1) -> RunwaySummary {
        // Transfers move money between the household's own accounts; they don't change its cash.
        let entries = entries.filter { !$0.isTransfer }
        let firstDate = entries.map(\.date).min() ?? today
        let past = Schedule.expand(entries, from: firstDate, to: today)
        let balance = startingBalance + past.reduce(0) { $0 + $1.signedAmount }

        let average = averageOneTime(past, today: today, lookbackMonths: lookbackMonths)
        let averageNet = average.income - average.expenses

        let nextMonth = Schedule.expand(entries.filter(isScheduled), from: today.adding(days: 1), to: today.adding(months: 1))
        let projection = project(entries, balance: balance, averageNet: averageNet, today: today,
                                 maxProjectionMonths: maxProjectionMonths)

        // The next 12 months: scheduled entries exactly, plus a year of the one-time averages.
        let yearAhead = Schedule.expand(entries, from: today.adding(days: 1), to: today.adding(years: 1))
        let yearAheadIncome = sum(yearAhead.filter { $0.entry.isIncome && !$0.entry.isBorrowing }) + average.income * 12
        let yearAheadExpenses = sum(yearAhead.filter { !$0.entry.isIncome }) + average.expenses * 12
        let yearAheadDebt = sum(yearAhead.filter { $0.entry.isDebtPayment && !$0.entry.isIncome })

        // This financial year: what already happened, plus what is expected until it ends.
        let yearStart = FinancialYear.start(containing: today, startMonth: financialYearStartMonth)
        let yearEnd = yearStart.adding(years: 1).adding(days: -1)
        let savedSoFar = past.filter { $0.date >= yearStart }.reduce(0) { $0 + $1.signedAmount }
        let rest = Schedule.expand(entries, from: today.adding(days: 1), to: yearEnd).reduce(Decimal(0)) { $0 + $1.signedAmount }
            + averageNet / daysPerMonth * Decimal(yearEnd.dayNumber - today.dayNumber)

        var s = RunwaySummary()
        s.currentBalance = balance
        s.recurringMonthlyIncome = sum(nextMonth.filter { $0.entry.isIncome })
        s.recurringMonthlyExpenses = sum(nextMonth.filter { !$0.entry.isIncome })
        s.averageOneTimeIncome = average.income
        s.averageOneTimeExpenses = average.expenses
        s.runwayMonths = projection.months
        s.zeroCashDate = projection.zeroDate
        s.zeroCashCause = projection.cause
        s.yearAheadIncome = yearAheadIncome
        s.yearAheadExpenses = yearAheadExpenses
        s.yearAheadLivingCosts = yearAheadExpenses - yearAheadDebt
        s.yearStart = yearStart
        s.yearEnd = yearEnd
        s.yearSavedSoFar = savedSoFar
        s.yearExpectedRest = rest.cents
        s.averagingMonths = average.months
        s.usedPartialMonth = average.partial
        s.history = history(startingBalance: startingBalance, past: past, today: today, months: historyMonths)
        s.projection = projection.points
        return s
    }

    private static func sum(_ occurrences: [Occurrence]) -> Decimal { occurrences.reduce(0) { $0 + $1.amount } }

    private static func isScheduled(_ entry: EntryRecord) -> Bool { entry.isRecurring || entry.isDebtPayment }

    /// Average monthly one-time income and spending over the last complete months, not before the first entry.
    /// Recurring entries and debt payments are left out: the projection places them exactly.
    private static func averageOneTime(_ past: [Occurrence], today: Day, lookbackMonths: Int)
        -> (income: Decimal, expenses: Decimal, months: Int, partial: Bool) {
        let currentMonth = today.monthStart
        var windowEnd = currentMonth
        var windowStart = currentMonth.adding(months: -lookbackMonths)
        if let first = past.first, first.date.monthStart > windowStart { windowStart = first.date.monthStart }
        var months = Day.monthsBetween(windowStart, windowEnd)
        var partial = false
        if months <= 0 {
            windowStart = currentMonth
            windowEnd = currentMonth.adding(months: 1)
            months = 1
            partial = true
        }
        let oneTime = past.filter { !isScheduled($0.entry) && $0.date >= windowStart && $0.date < windowEnd }
        let income = sum(oneTime.filter { $0.entry.isIncome })
        let expenses = sum(oneTime.filter { !$0.entry.isIncome })
        return (income / Decimal(months), expenses / Decimal(months), months, partial)
    }

    /// Walks forward day by day: scheduled times land on their dates, the one-time average is spread over the
    /// days. Day steps matter: a big bill mid-month empties the account on that day, not on an averaged date.
    private static func project(_ entries: [EntryRecord], balance: Decimal, averageNet: Decimal, today: Day,
                                maxProjectionMonths: Int) -> (points: [BalancePoint], months: Double?, zeroDate: Day?, cause: String?) {
        var points = [BalancePoint(date: today, balance: balance)]
        if balance <= 0 { return (points, 0, today, nil) }

        let horizon = today.adding(months: maxProjectionMonths)
        let byDay = Dictionary(grouping: Schedule.expand(entries, from: today.adding(days: 1), to: horizon), by: \.date)
        let daily = averageNet / daysPerMonth
        var running = balance
        var nextPointMonth = 1
        let lastYearStart = horizon.adding(years: -1)
        var balanceAtLastYearStart = balance

        var day = today.adding(days: 1)
        while day <= horizon {
            let due = byDay[day] ?? []
            running += daily + due.reduce(0) { $0 + $1.signedAmount }
            if running <= 0 {
                let biggest = due.filter { !$0.entry.isIncome }.max { $0.amount < $1.amount }
                let cause = biggest.flatMap { $0.amount > -daily ? $0.entry.description : nil }
                points.append(BalancePoint(date: day, balance: 0))
                return (points, Double(day.dayNumber - today.dayNumber) / daysPerMonth.double, day, cause)
            }
            if day == lastYearStart { balanceAtLastYearStart = running }
            if day == today.adding(months: nextPointMonth) {
                points.append(BalancePoint(date: day, balance: running.cents))
                nextPointMonth += 1
            }
            day = day.adding(days: 1)
        }

        let lastYearNet = running - balanceAtLastYearStart
        if lastYearNet >= 0 {
            // Sustainable: keep the chart readable rather than years of growth.
            return (Array(points.prefix(sustainableProjectionMonths + 1)), nil, nil, nil)
        }
        // Still shrinking past the horizon: extrapolate at the last year's rate.
        let runway = Double(maxProjectionMonths) + (running / (-lastYearNet / 12)).double
        return (points, runway, today.adding(days: Int((runway * daysPerMonth.double).rounded())), nil)
    }

    /// Balance at the end of each month (today for the current month).
    private static func history(startingBalance: Decimal, past: [Occurrence], today: Day, months: Int) -> [BalancePoint] {
        guard let first = past.first else { return [BalancePoint(date: today, balance: startingBalance)] }
        let currentMonth = today.monthStart
        var firstMonth = first.date.monthStart
        let earliest = currentMonth.adding(months: -(months - 1))
        if firstMonth < earliest { firstMonth = earliest }
        func balance(at date: Day) -> Decimal {
            startingBalance + past.filter { $0.date <= date }.reduce(0) { $0 + $1.signedAmount }
        }
        let opening = firstMonth.adding(days: -1)
        var points = [BalancePoint(date: opening, balance: balance(at: opening))]
        var month = firstMonth
        while month <= currentMonth {
            let end = month.adding(months: 1).adding(days: -1)
            let date = end < today ? end : today
            points.append(BalancePoint(date: date, balance: balance(at: date)))
            month = month.adding(months: 1)
        }
        return points
    }
}

public enum FinancialYear {
    /// The first day of the financial year that contains `day`.
    public static func start(containing day: Day, startMonth: Int) -> Day {
        Day(day.month >= startMonth ? day.year : day.year - 1, startMonth, 1)
    }
}
