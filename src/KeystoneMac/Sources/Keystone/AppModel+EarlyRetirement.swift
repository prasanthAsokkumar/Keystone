import Foundation
import KeystoneKit

/// Retirement ▸ Retire Early (S-083): when the household could stop working, from the figures already in Keystone.
struct EarlyRetirementPage {
    let input: EarlyRetirement.Input
    let plan: EarlyRetirement.Result
    /// The savings that count, at each month end of the last year and today.
    let history: [EarlyRetirement.Point]
    let months: [EarlyRetirement.MonthSaved]
    /// Today's spending a month, without 3a.
    let spendingNow: Decimal
    /// Members whose pension savings are left out until their birth date is known.
    let missingBirthDates: [Member]

    var changeInAYear: Decimal { (history.last?.total ?? 0) - (history.first?.total ?? 0) }
}

extension AppModel {
    func earlyRetirement(today: Day = .today) -> EarlyRetirementPage {
        let ledger = ledger(today: today)
        let all = ledger.summary
        // Without 3a: paying in is saving, not spending.
        let other = Runway.calculate(startingBalance: 0, entries: ledger.records.filter { $0.category != SwissPension.pillar3aCategory },
                                     today: today, financialYearStartMonth: settings.financialYearStartMonth)
        let assets = assets, pensions = pensionAccounts
        let hasProperty = assets.contains { $0.kind == .property && $0.value(on: today) > 0 }
        // Debts that run for long are set against a home, if there is one, and their payments go on. The others are paid off first.
        let debts = debts.map(\.plan)
        let homeDebts = hasProperty ? debts.filter(\.isLongRunning) : []
        let otherDebts = hasProperty ? debts.filter { !$0.isLongRunning } : debts

        func owed(_ debts: [DebtPlan], on day: Day) -> Decimal { debts.reduce(0) { $0 + (day < $1.terms.start ? 0 : $1.owed(on: day)) } }
        func isLocked(_ account: PensionAccount) -> Bool { account.pillar.hasSavings && account.pillar != .pillar3b }
        /// Cash, investments and 3b, less debts; a home covers its own.
        func free(on day: Day) -> Decimal {
            let cash = ledger.accounts.reduce(Decimal(0)) { $0 + ledger.balance(of: $1, on: day) }
            let invested = assets.filter(\.kind.hasUnits).reduce(Decimal(0)) { $0 + $1.value(on: day) }
            let home = assets.filter { $0.kind == .property }.reduce(Decimal(0)) { $0 + $1.value(on: day) }
            let private3b = RetirementSavings.total(pensions.filter { $0.pillar == .pillar3b }.map { ($0.pillar, $0.figures) }, on: day)
            return cash + invested + private3b - owed(otherDebts, on: day) - max(0, owed(homeDebts, on: day) - home)
        }

        let counted = pensions.filter { isLocked($0) && $0.member?.birthDate != nil }
        let paidInto3a = pillar3aYear(today: today)
        var locked = counted.map { account in
            EarlyRetirement.Locked(opens: account.member!.birthDate!.adding(years: SwissPension.pillar3aEarliestWithdrawalAge),
                                   balance: RetirementSavings.latest(account.figures, on: today)?.balance ?? 0,
                                   perYear: account.pillar == .pensionFund ? account.latest?.paidIn ?? 0 : 0)
        }
        // This year's 3a payments go on, whichever account they go into.
        for year in paidInto3a {
            guard let born = year.member.birthDate, year.paid + year.planned > 0 else { continue }
            locked.append(.init(opens: born.adding(years: SwissPension.pillar3aEarliestWithdrawalAge), balance: 0, perYear: year.paid + year.planned))
        }

        let ahv = !settings.earlyCountsAHV ? [] : pensions.filter { $0.pillar == .ahv }.compactMap { account -> EarlyRetirement.Pension? in
            guard let born = account.member?.birthDate, let yearly = account.latest?.projectedPension else { return nil }
            return .init(starts: born.adding(years: SwissPension.retirementAge), perMonth: (yearly / 12).cents)
        }

        // Paying back a debt adds to what is owned, unless it is set against a home.
        let nextYear = today.adding(years: 1)
        let repaid = max(0, owed(otherDebts, on: today) - owed(otherDebts, on: nextYear))
        let spending = (other.yearAheadLivingCosts + homeDebts.reduce(0) { $0 + $1.paid(after: today, upTo: nextYear) }) / 12
        let input = EarlyRetirement.Input(today: today, free: free(on: today),
                                          freePerMonth: ((all.yearAheadIncome - all.yearAheadExpenses + repaid) / 12).cents,
                                          locked: locked, pensions: ahv, spendingPerMonth: (spending * Decimal(settings.earlySpendPercent) / 100).cents,
                                          yearlyReturn: settings.earlyReturn, withdrawal: settings.earlyWithdrawal)
        /// Before an account's first letter its balance is unknown: the first one stands in, so adding it doesn't look like a gain.
        func lockedSavings(on day: Day) -> Decimal {
            counted.reduce(0) { sum, account in
                let figures = account.figures
                return sum + ((RetirementSavings.latest(figures, on: day) ?? figures.min { $0.date < $1.date })?.balance ?? 0)
            }
        }
        let history = NetWorth.days(months: 13, today: today).map { day in
            EarlyRetirement.Point(date: day, total: free(on: day) + lockedSavings(on: day))
        }
        let missing = members.filter { member in member.birthDate == nil && pensions.contains { isLocked($0) && $0.member === member } }
        return EarlyRetirementPage(input: input, plan: EarlyRetirement.plan(input), history: history,
                                   months: EarlyRetirement.monthsSaved(ledger.records, today: today), spendingNow: spending.cents,
                                   missingBirthDates: missing)
    }

    /// The end of the year the household wants to stop in; nil without a goal.
    var earlyGoal: Day? { settings.earlyGoalYear > 0 ? Day(settings.earlyGoalYear, 12, 31) : nil }

    /// How old each member with a pension account is on a day: "Lukas 52 · Anna 50".
    func ages(on day: Day) -> String {
        let earners = members.filter { member in pensionAccounts.contains { $0.member === member } }
        return earners.compactMap { member in
            member.birthDate.map { born in
                let hadBirthday = (day.month, day.day) >= (born.month, born.day)
                return "\(member.name.split(separator: " ").first.map(String.init) ?? member.name) \(day.year - born.year - (hadBirthday ? 0 : 1))"
            }
        }.joined(separator: " · ")
    }
}
