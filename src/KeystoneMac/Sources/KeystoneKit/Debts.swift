import Foundation

/// A debt's terms as the plan needs them (S-023).
public struct DebtTerms: Sendable {
    public var name: String
    /// Owed on `start`; only payments after it are planned.
    public var balance: Decimal
    public var start: Day
    /// Yearly interest in percent, like 4.5.
    public var yearlyRate: Decimal
    /// Paid every month; 0 means paid all at once on `firstPayment`. For interest only: principal repaid on top
    /// of the interest each month, 0 when none is planned.
    public var monthlyPayment: Decimal
    public var firstPayment: Day
    /// Interest every month on what is owed; the principal is repaid when there is money for it.
    public var interestOnly: Bool
    /// Paid on top of the plan; negative when more was borrowed (S-024).
    public var extras: [(date: Day, amount: Decimal)]

    public init(name: String, balance: Decimal, start: Day, yearlyRate: Decimal = 0, monthlyPayment: Decimal = 0,
                firstPayment: Day, interestOnly: Bool = false, extras: [(date: Day, amount: Decimal)] = []) {
        self.name = name
        self.balance = balance
        self.start = start
        self.yearlyRate = yearlyRate
        self.monthlyPayment = monthlyPayment
        self.firstPayment = firstPayment
        self.interestOnly = interestOnly
        self.extras = extras
    }

    public var isLumpSum: Bool { !interestOnly && monthlyPayment <= 0 }
    /// Everything borrowed: the recorded balance plus later borrowing.
    public var totalBorrowed: Decimal { balance + extras.filter { $0.date >= start && $0.amount < 0 }.reduce(0) { $0 - $1.amount } }
}

/// The repayment schedule of one debt: regular payments, extra payments and interest. Same rules as the earlier app.
public struct DebtPlan: Sendable {
    public struct Step: Sendable, Equatable {
        public var date: Day
        /// Negative for money borrowed.
        public var payment: Decimal
        public var interest: Decimal
        public var balanceAfter: Decimal
        public var isExtra: Bool
    }

    /// Bound on regular payments, so a debt whose payments never cover the interest still ends.
    public static let maxPayments = 600

    public let terms: DebtTerms
    public let steps: [Step]
    /// False when the payments don't keep up with the interest, or no repayment is planned.
    public let paysOff: Bool

    /// Interest only with no repayment planned: interest runs until it is repaid.
    public var isOpenEnded: Bool { !paysOff && terms.interestOnly && terms.monthlyPayment <= 0 }
    public var payoffDate: Day? { paysOff ? (steps.last?.date ?? terms.start) : nil }
    /// More than ten years, or no end: the kind of debt a home has, unlike a car loan (S-083).
    public var isLongRunning: Bool { payoffDate.map { $0 > terms.start.adding(years: 10) } ?? true }
    /// What is paid after one day and up to another, extra payments and borrowing left out.
    public func paid(after start: Day, upTo end: Day) -> Decimal {
        steps.filter { !$0.isExtra && $0.date > start && $0.date <= end }.reduce(0) { $0 + $1.payment }
    }
    public func owed(on day: Day) -> Decimal { steps.last { $0.date <= day }?.balanceAfter ?? terms.balance }
    public func interest(after day: Day) -> Decimal { steps.filter { $0.date > day }.reduce(0) { $0 + $1.interest } }
    public func payments(after day: Day) -> Int { steps.filter { !$0.isExtra && $0.date > day }.count }
    /// The first regular payment after a day, for "next payment".
    public func nextPayment(after day: Day) -> Step? { steps.first { !$0.isExtra && $0.date > day } }

    /// Interest compounds monthly and is charged on each regular payment date. A debt paid at once is charged
    /// for the whole months between start and its due date. Extra payments lower the balance on their date
    /// without interest. Interest only is charged on what was owed before each payment date, so principal
    /// repaid on a payment date lowers next month's interest, not that day's.
    public static func build(_ terms: DebtTerms) -> DebtPlan {
        let monthlyRate = terms.yearlyRate / 100 / 12
        var balance = terms.balance
        var steps: [Step] = []
        let extras = terms.extras.filter { $0.date >= terms.start }
            .enumerated().sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }.map(\.element)
        var nextExtra = 0

        func applyExtras(upTo date: Day, inclusive: Bool) {
            while nextExtra < extras.count, extras[nextExtra].date < date || inclusive && extras[nextExtra].date == date {
                let extra = extras[nextExtra]
                nextExtra += 1
                if extra.amount < 0 {
                    // Borrowed more: the debt grows by that amount.
                    balance -= extra.amount
                    steps.append(Step(date: extra.date, payment: extra.amount, interest: 0, balanceAfter: balance, isExtra: true))
                    continue
                }
                guard balance > 0 else { continue }
                let paid = min(extra.amount, balance)
                balance -= paid
                steps.append(Step(date: extra.date, payment: paid, interest: 0, balanceAfter: balance, isExtra: true))
            }
        }
        // Once paid off, the plan only goes on if more is borrowed later.
        func borrowsLater() -> Bool { extras[nextExtra...].contains { $0.amount < 0 } }

        var regular = 0
        var month = 0
        while (balance > 0 || borrowsLater()) && regular < maxPayments {
            defer { month += 1 }
            let due = terms.isLumpSum ? terms.firstPayment : terms.firstPayment.adding(months: month)
            // Extras on a payment day count before that day's payment, except interest only,
            // where that day's interest is still owed on the earlier balance.
            applyExtras(upTo: due, inclusive: !terms.interestOnly)
            if balance <= 0 {
                if !terms.isLumpSum && borrowsLater() { continue }
                break
            }
            if due <= terms.start {
                if terms.isLumpSum { break }
                continue  // already in the recorded balance
            }
            if terms.interestOnly {
                let interest = (balance * monthlyRate).cents
                let principal = min(terms.monthlyPayment, balance)
                balance -= principal
                regular += 1
                steps.append(Step(date: due, payment: interest + principal, interest: interest, balanceAfter: balance, isExtra: false))
                continue
            }
            let interest: Decimal
            if terms.isLumpSum {
                let months = Day.monthsBetween(terms.start, due)
                var growth: Decimal = 1
                for _ in 0..<max(months, 0) { growth *= 1 + monthlyRate }
                interest = (balance * (growth - 1)).cents
            } else {
                interest = (balance * monthlyRate).cents
            }
            balance += interest
            let payment = terms.isLumpSum ? balance : min(terms.monthlyPayment, balance)
            balance -= payment
            regular += 1
            steps.append(Step(date: due, payment: payment, interest: interest, balanceAfter: balance, isExtra: false))
            if terms.isLumpSum { break }
        }
        applyExtras(upTo: Day(9999, 12, 31), inclusive: true)
        return DebtPlan(terms: terms, steps: steps, paysOff: balance <= 0)
    }

    public static let repaymentCategory = "Debt repayment"

    /// Every step as a one-time entry, so cash history and how long the money lasts include it.
    /// Borrowed money comes in as income that isn't earnings.
    /// `name` stands in for the debt's own name while names are hidden (S-082).
    public func records(firstID: Int, accountID: Int?, name: String? = nil) -> [EntryRecord] {
        let name = name ?? terms.name
        return steps.enumerated().map { index, step in
            let borrowed = step.payment < 0
            let text = borrowed ? "\(name) (borrowed)"
                : step.isExtra ? "\(name) (extra payment)"
                : terms.interestOnly && step.payment == step.interest ? "\(name) interest"
                : "\(name) payment"
            return EntryRecord(id: firstID + index, description: text, category: Self.repaymentCategory,
                               amount: borrowed ? -step.payment : step.payment, kind: borrowed ? .income : .expense,
                               date: step.date, accountID: accountID, isDebtPayment: true)
        }
    }
}
