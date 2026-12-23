import Foundation
import SwiftData
import KeystoneKit

/// Deductions no booking shows, entered by hand on Taxes (S-078, S-088), in the order of the tax return. The raw value is stored.
enum TaxExtra: String, CaseIterable, Identifiable {
    /// `support` held alimony and support together before S-088; it is alimony now.
    case commuting, meals, training, contributions, parties, property, support, inNeed, disability, bankFees
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .commuting: "Way to Work"
        case .meals: "Meals at Work"
        case .training: "Job Training"
        case .contributions: "AHV and Pension Fund, Paid Yourself"
        case .parties: "Political Parties"
        case .property: "Property Costs above Its Income"
        case .support: "Alimony"
        case .inNeed: "Support for Someone in Need"
        case .disability: "Disability and Care"
        case .bankFees: "Custody Fees"
        }
    }

    var help: LocalizedStringResource {
        switch self {
        case .commuting: "Usually what public transport costs, for the whole year. The federation and most cantons have a cap."
        case .meals: "The extra cost when you can’t eat at home: up to CHF 3,200 a year per person, CHF 1,600 with a subsidised canteen."
        case .training: "Courses for your job that you paid yourself, not a first education. Up to CHF 13,000 a year per person for the federation."
        case .contributions: "AHV, IV and EO without a job, or pension fund contributions missing on the salary certificate. Not buy-ins: book those as expenses."
        case .parties: "Membership fees and donations to a party. Up to CHF 10,600 for the federation; cantons have their own limit."
        case .property: "Only for property sold before this year, or that you own with others."
        case .support: "Paid to a former or separated partner, also for children under 18."
        case .inNeed: "For one person who can’t earn a living, not your partner or children. The federation asks for at least CHF 6,800 a year."
        case .disability: "What you paid yourself. Counts in full, without the 5% for medical costs. Keystone takes it off your Medical costs, so nothing counts twice."
        case .bankFees: "What the bank charges to hold and manage investments, not for trades."
        }
    }

    /// The tariffs apply the federation's and the canton's limit to these.
    var hasLimitsByCanton: Bool { [.training, .parties, .inNeed].contains(self) }

    /// The part that can be deducted, by the federation's or the canton's limit, whichever is higher; the canton's own cap on the way
    /// to work comes later, with the tariffs.
    func counted(_ amount: Decimal, earners: Int, canton: String?) -> Decimal {
        func higher(_ part: (DeductionLimits) -> Double) -> Decimal {
            Decimal(max(part(.federal), canton.map { part(.canton($0)) } ?? 0))
        }
        return switch self {
        case .commuting: earners > 0 ? amount : 0
        case .meals: min(amount, 3_200 * Decimal(earners))
        case .training: higher { $0.trainingCounted(amount.double, earners: earners) }
        case .parties: higher { $0.partiesCounted(amount.double) }
        case .inNeed: higher { $0.supportCounted(amount.double) }
        case .contributions, .property, .support, .disability, .bankFees: amount
        }
    }
}

/// What could lower a year's tax.
struct TaxSavings {
    enum Action { case payPillar3a, moneyFound, none }

    /// Something still to do, with about how much less tax it means; nil without a commune.
    struct Step: Identifiable {
        let id: String
        let title: String
        let detail: String
        var saving: Double?
        var action = Action.none
    }

    var steps: [Step] = []
    /// What each deduction entered by hand saves.
    var entered: [TaxExtra: Double] = [:]
    /// Things to think of that Keystone can't put a figure on.
    var reminders: [Step] = []
}

extension AppModel {
    func taxExtras(_ year: Int) -> [TaxExtra: Decimal] {
        var found: [TaxExtra: Decimal] = [:]
        for line in settings.taxExtras {
            let parts = line.split(separator: " ")
            guard parts.count == 3, Int(parts[0]) == year, let kind = TaxExtra(rawValue: String(parts[1])),
                  let amount = Decimal(string: String(parts[2]), locale: Locale(identifier: "en_US_POSIX")), amount > 0 else { continue }
            found[kind] = amount
        }
        return found
    }

    func setTaxExtra(_ amount: Decimal?, _ kind: TaxExtra, for year: Int) {
        guard taxExtras(year)[kind] != amount.flatMap({ $0 > 0 ? $0 : nil }) else { return }
        settings.taxExtras.removeAll { $0.hasPrefix("\(year) \(kind.rawValue) ") }
        if let amount, amount > 0 { settings.taxExtras.append("\(year) \(kind.rawValue) \(amount)") }
        save()
    }

    func taxSavings(_ year: Int, today: Day = .today) -> TaxSavings {
        let facts = taxYearReport(year, today: today).facts
        let now = taxBreakdown(year, facts: facts)?.total
        /// How much the tax falls when the year's figures change like this.
        func saving(_ change: (inout TaxFacts) -> Void) -> Double? {
            var changed = facts
            change(&changed)
            guard let now, let then = taxBreakdown(year, facts: changed)?.total else { return nil }
            return max(0, now - then)
        }
        let start = Day(year, 1, 1), end = Day(year, 12, 31)
        let entries = fetch(Entry.self).filter { $0.kind == .expense }
        func total(_ category: String, _ member: Member? = nil) -> Decimal {
            entries.filter { $0.category == category && (member == nil || $0.member === member) }.reduce(0) { $0 + $1.total(from: start, to: end) }
        }
        var result = TaxSavings()

        // Money can only be paid in until the year ends.
        if today <= end {
            for salary in facts.salaries {
                guard let member = salary.member, salary.amount > 0 else { continue }
                // The small limit: the large one needs to be sure there is no pension fund.
                let room = SwissPension.pillar3aLimit(year: year, hasPensionFund: true) - total(SwissPension.pillar3aCategory, member)
                guard room >= 100 else { continue }
                result.steps.append(.init(id: "3a:\(member.uuid)", title: String(localized: "\(member.name): pay \(Money.text(room)) more into pillar 3a"),
                                          detail: String(localized: "It has to arrive by 31 December \(String(year)). Recorded payments are already taken off."),
                                          saving: saving { $0.deductions += room }, action: .payPillar3a))
            }
            for account in pensionAccounts where account.pillar == .pensionFund {
                let potential = (account.latest?.buyInPotential ?? 0) - total("Pension fund buy-in", account.member)
                guard potential >= 1_000 else { continue }
                let part = min(potential, 10_000)
                result.steps.append(.init(id: "buyin:\(account.uuid)", title: String(localized: "\(account.name): buy in \(Money.text(part))"),
                                          detail: String(localized: "Up to \(Money.text(potential)) is possible by your last statement. Capital can’t be withdrawn for 3 years afterwards."),
                                          saving: saving { $0.deductions += part }, action: .payPillar3a))
            }
        }

        // Deductible, but filed under another category
        var donations = Decimal(0), childcare = Decimal(0)
        for entry in entries {
            guard let category = MoneyFinder.missedDeduction(text: entry.summary, category: entry.category) else { continue }
            let amount = entry.total(from: start, to: end)
            if category == "Childcare" { childcare += amount } else { donations += amount }
        }
        if donations + total("Donations") < MoneyFinder.donationMinimum { donations = 0 }
        if donations + childcare > 0 {
            result.steps.append(.init(id: "category", title: String(localized: "Expenses of \(Money.text(donations + childcare)) may be deductible"),
                                      detail: String(localized: "They look like donations or childcare but are in another category."),
                                      saving: saving { $0.deductions += donations; $0.childcare += childcare }, action: .moneyFound))
        }
        result.steps.sort { ($0.saving ?? 0) > ($1.saving ?? 0) }

        // Entered by hand: what each one saves now
        for (kind, amount) in taxExtras(year) {
            var without = facts
            switch kind {
            case .commuting: without.commuting = 0
            case .meals: without.meals = 0
            case .training: without.training = 0
            case .parties: without.parties = 0
            case .inNeed: without.inNeed = 0
            // Without it, the costs are medical ones again.
            case .disability: without = taxYearReport(year, today: today, leavingOut: kind).facts
            case .contributions, .property, .support, .bankFees: without.deductions -= amount
            }
            if let now, let then = taxBreakdown(year, facts: without)?.total { result.entered[kind] = max(0, then - now) }
        }

        // Worth a thought
        func remind(_ id: String, _ title: LocalizedStringResource, _ detail: String) {
            result.reminders.append(.init(id: id, title: String(localized: title), detail: detail))
        }
        let medical = max(0, total("Medical costs") - claimsPaidBack(in: year) - (taxExtras(year)[.disability] ?? 0))
        let threshold = TaxRules.medicalThreshold(netIncome: facts.salaries.reduce(facts.otherIncome) { $0 + $1.amount } - facts.deductions - facts.childcare - facts.commuting - facts.meals
            - facts.training - facts.parties - facts.inNeed)
        if medical < threshold {
            remind("medical", "Medical and dental costs",
                   String(localized: "\(Money.text(medical)) recorded; they count above \(Money.text(threshold)). Costs of a disability count from the first franc."))
        }
        if total("Donations") + donations < MoneyFinder.donationMinimum {
            remind("donations", "Donations", String(localized: "From CHF 100 a year in total, to recognised charities."))
        }
        if facts.childcare == 0 && childcare == 0 && taxChildAges(year).contains(where: { $0 <= 14 }) {
            remind("childcare", "Childcare", String(localized: "Paid care for children under 14 while the parents work."))
        }
        if year >= 2026 && today <= end {
            remind("3agap", "A gap in pillar 3a from 2025 on",
                   String(localized: "If you paid in less than the limit in an earlier year, you may be able to make up for it now. Ask your 3a provider."))
        }
        if assets.contains(where: { $0.kind == .property }) {
            remind("home", "Upkeep of your home", String(localized: "Maintenance and many energy-saving works are deductible. Keep the bills."))
        }
        remind("withholding", "The 35% withheld on interest and dividends", String(localized: "You get it back if you declare the accounts and shares."))
        return result
    }

    func act(on action: TaxSavings.Action) {
        switch action {
        case .payPillar3a: show(.pensionAccounts)
        case .moneyFound: show(.moneyFound)
        case .none: break
        }
    }
}
