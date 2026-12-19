import Foundation

/// How to pay off several debts (S-084).
public enum PayoffMethod: String, CaseIterable, Sendable {
    /// Every debt by its own plan, nothing extra.
    case asPlanned
    /// The extra money goes to the debt with the highest interest; costs the least.
    case highestInterest
    /// The extra money goes to the smallest debt; the first one is gone soonest.
    case smallestFirst
}

/// One way out of debt, month by month, by the same interest rules as `DebtPlan`. Except as planned, the extra money goes
/// to one debt at a time on the 1st of each month, and a debt that is paid off passes its payment on to the next.
public struct DebtPayoff: Sendable, Equatable {
    /// As long as `DebtPlan` looks ahead.
    static let maxMonths = DebtPlan.maxPayments

    public let method: PayoffMethod
    /// When each debt is paid off, in the order given; nil when it isn't within 50 years.
    public let paidOff: [Day?]
    /// Interest paid from today on.
    public let interest: Decimal

    /// When the last debt is gone.
    public var freeOn: Day? { paidOff.contains(nil) ? nil : paidOff.compactMap { $0 }.max() }

    /// The debts in the order the extra money goes to them, by what is owed today.
    public let order: [Int]

    /// Whether extra money goes to one debt before another.
    private static func comesFirst(_ a: Running, _ b: Running, _ method: PayoffMethod) -> Bool {
        if method == .highestInterest, a.rate != b.rate { return a.rate > b.rate }
        return a.balance != b.balance ? a.balance < b.balance : a.rate > b.rate
    }

    private struct Running {
        let terms: DebtTerms
        let rate: Decimal
        var balance: Decimal
        var paidOff: Day?
        /// What its regular payment frees once it is paid off.
        let payment: Decimal
        /// Extra payments and borrowing already planned after today.
        var planned: [(date: Day, amount: Decimal)]
    }

    /// `extra` is paid every month from next month, `once` today.
    public static func run(_ debts: [DebtTerms], method: PayoffMethod, extra: Decimal = 0, once: Decimal = 0, today: Day) -> DebtPayoff {
        var interest = Decimal(0)
        var running = debts.map { terms -> Running in
            let rate = terms.yearlyRate / 100 / 12
            var balance = DebtPlan.build(terms).owed(on: today)
            if terms.isLumpSum, balance > 0 {
                // Its interest has been adding up since the start.
                for _ in 0..<max(0, Day.monthsBetween(terms.start, today)) {
                    let grown = (balance * rate).cents
                    balance += grown
                    interest += grown
                }
            }
            return Running(terms: terms, rate: rate, balance: balance, paidOff: balance > 0 ? nil : today,
                           payment: terms.interestOnly ? terms.monthlyPayment + (balance * rate).cents : terms.monthlyPayment,
                           planned: terms.extras.filter { $0.date > today }.sorted { $0.date < $1.date })
        }

        func lower(_ index: Int, by amount: Decimal, on day: Day) -> Decimal {
            let paid = min(amount, running[index].balance)
            running[index].balance -= paid
            if running[index].balance <= 0 { running[index].paidOff = day }
            return paid
        }
        /// Puts money on one debt at a time, in the method's order.
        func payExtra(_ money: Decimal, on day: Day) {
            var left = money
            while left > 0 {
                let open = running.indices.filter { running[$0].balance > 0 }
                guard let next = open.min(by: { comesFirst(running[$0], running[$1], method) }) else { return }
                left -= lower(next, by: left, on: day)
            }
        }
        func payRegular(_ index: Int, on due: Day) {
            let terms = running[index].terms
            guard running[index].balance > 0, due > max(today, terms.start) else { return }
            if terms.isLumpSum {
                if due >= terms.firstPayment { _ = lower(index, by: running[index].balance, on: terms.firstPayment) }
                return
            }
            let grown = (running[index].balance * running[index].rate).cents
            interest += grown
            if terms.interestOnly {
                _ = lower(index, by: terms.monthlyPayment, on: due)
            } else {
                running[index].balance += grown
                _ = lower(index, by: terms.monthlyPayment, on: due)
            }
        }

        let order = running.indices.sorted { comesFirst(running[$0], running[$1], method) }
        if method != .asPlanned { payExtra(once, on: today) }
        for month in 0...maxMonths {
            let first = today.monthStart.adding(months: month), last = first.adding(months: 1).adding(days: -1)
            func due(_ index: Int) -> Day? {
                let start = running[index].terms.firstPayment
                let months = (first.year - start.year) * 12 + first.month - start.month
                return months < 0 ? nil : start.adding(months: months)
            }
            // Freed by debts that were gone before this month.
            let freed = running.reduce(Decimal(0)) { $0 + ($1.paidOff.map { $0 < first } ?? false ? $1.payment : 0) }
            // Interest only: the 1st's interest is still owed on what was there before the extra money.
            let before = running.indices.filter { running[$0].terms.interestOnly && due($0) == first }
            before.forEach { payRegular($0, on: first) }
            if method != .asPlanned, month > 0 { payExtra(extra + freed, on: first) }
            for index in running.indices {
                while let next = running[index].planned.first, next.date <= last {
                    running[index].planned.removeFirst()
                    if next.amount < 0 {
                        running[index].balance -= next.amount
                        running[index].paidOff = nil
                    } else if running[index].balance > 0 {
                        _ = lower(index, by: next.amount, on: next.date)
                    }
                }
                if running[index].terms.isLumpSum {
                    let terms = running[index].terms
                    if running[index].balance > 0, terms.firstPayment > today {
                        // A month's interest on each monthly day since the start, until it is due.
                        let day = terms.start.adding(months: (first.year - terms.start.year) * 12 + first.month - terms.start.month)
                        if day > today, day > terms.start, day <= terms.firstPayment {
                            let grown = (running[index].balance * running[index].rate).cents
                            running[index].balance += grown
                            interest += grown
                        }
                        if terms.firstPayment <= last { payRegular(index, on: terms.firstPayment) }
                    }
                } else if !before.contains(index), let day = due(index) {
                    payRegular(index, on: day)
                }
            }
            if running.allSatisfy({ $0.balance <= 0 && !$0.planned.contains { $0.amount < 0 } }) { break }
        }
        return DebtPayoff(method: method, paidOff: running.map(\.paidOff), interest: interest, order: order)
    }
}

/// The methods side by side, and the one that costs the least (S-084).
public struct PayoffComparison: Sendable, Equatable {
    public let asPlanned: DebtPayoff
    public let highestInterest: DebtPayoff
    public let smallestFirst: DebtPayoff
    /// The least interest. When both cost the same, the one that makes more of CHF 100 extra; then the smallest debt
    /// first, as a debt is gone sooner.
    public let suggested: DebtPayoff
    /// The suggested way with CHF 100 more a month than entered.
    public let withMore: DebtPayoff

    public static let step: Decimal = 100

    public init(_ debts: [DebtTerms], extra: Decimal, once: Decimal, today: Day) {
        func run(_ method: PayoffMethod, _ extra: Decimal) -> DebtPayoff {
            DebtPayoff.run(debts, method: method, extra: extra, once: once, today: today)
        }
        asPlanned = run(.asPlanned, 0)
        highestInterest = run(.highestInterest, extra)
        smallestFirst = run(.smallestFirst, extra)
        let more = (interest: run(.highestInterest, extra + Self.step), small: run(.smallestFirst, extra + Self.step))
        let interestWins = Self.interestFirstWins(highestInterest, smallestFirst) ?? Self.interestFirstWins(more.interest, more.small) ?? false
        suggested = interestWins ? highestInterest : smallestFirst
        withMore = interestWins ? more.interest : more.small
    }

    /// Nil when it makes no difference worth a franc.
    private static func interestFirstWins(_ interest: DebtPayoff, _ small: DebtPayoff) -> Bool? {
        switch (interest.freeOn, small.freeOn) {
        case (nil, nil): nil
        case (_?, nil): true
        case (nil, _?): false
        default: abs(interest.interest - small.interest) < 1 ? nil : interest.interest < small.interest
        }
    }

    /// Months from today until a day, counting a started month.
    public static func months(until day: Day, today: Day) -> Int {
        let whole = (day.year - today.year) * 12 + day.month - today.month
        return max(0, day.day > today.day ? whole + 1 : whole)
    }
}
