import Foundation
import SwiftData
import KeystoneKit

/// The Payoff Plan as the page shows it (S-084).
struct PayoffPlan {
    let debts: [Debt]
    let comparison: PayoffComparison
    let extra: Decimal
    let once: Decimal
    /// There are long debts like a mortgage next to others, so they can be left out.
    let canSkipLong: Bool
    /// What income leaves over in an average month of the next 12, and the cash above 3 months of living costs; nil when there is none
    /// or only one person's things show.
    let spareMonthly: Decimal?
    let spareNow: Decimal?
    let today: Day

    /// The suggested way ends sooner, or costs less, than leaving things as they are.
    var isWorthwhile: Bool {
        let (new, old) = (comparison.suggested, comparison.asPlanned)
        guard let end = new.freeOn else { return false }
        return old.freeOn.map { end < $0 || new.interest < old.interest - 1 } ?? true
    }
    /// Whether the order makes a difference worth showing.
    var showsBothOrders: Bool {
        comparison.highestInterest.paidOff != comparison.smallestFirst.paidOff || comparison.highestInterest.interest != comparison.smallestFirst.interest
    }
}

extension AppModel {
    /// Nil when nothing is owed.
    func payoffPlan(for debts: [Debt], today: Day = .today) -> PayoffPlan? {
        func isLong(_ debt: Debt) -> Bool { let plan = debt.plan; return plan.isLongRunning && (plan.paysOff || plan.isOpenEnded) }
        let open = debts.filter { $0.plan.owed(on: today) > 0 }
        let short = open.filter { !isLong($0) }
        let canSkip = !short.isEmpty && short.count < open.count
        let counted = canSkip && settings.payoffSkipsLong ? short : open
        guard !counted.isEmpty else { return nil }
        let extra = max(0, settings.payoffExtra), once = max(0, settings.payoffOnce)
        var spareMonthly: Decimal?, spareNow: Decimal?
        if !isRestricted, personView == nil {
            let summary = ledger(today: today).summary
            func rounded(_ value: Decimal, to step: Decimal) -> Decimal? {
                var steps = value / step, whole = Decimal()
                NSDecimalRound(&whole, &steps, 0, .down)
                return whole > 0 ? whole * step : nil
            }
            spareMonthly = rounded((summary.yearAheadIncome - summary.yearAheadExpenses) / 12, to: 50)
            spareNow = rounded(summary.currentBalance - GoalProgress.emergencyFund(livingCostsPerMonth: summary.livingCostsPerMonth), to: 100)
        }
        return PayoffPlan(debts: counted, comparison: PayoffComparison(counted.map(\.terms), extra: extra, once: once, today: today),
                          extra: extra, once: once, canSkipLong: canSkip, spareMonthly: spareMonthly, spareNow: spareNow, today: today)
    }

    func setPayoff(extra: Decimal? = nil, once: Decimal? = nil) {
        if let extra, extra != settings.payoffExtra { settings.payoffExtra = extra }
        if let once, once != settings.payoffOnce { settings.payoffOnce = once }
        save()
    }
}
