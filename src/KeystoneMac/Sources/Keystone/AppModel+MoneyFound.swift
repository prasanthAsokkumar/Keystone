import Foundation
import SwiftData
import KeystoneKit

/// One thing in the household's figures worth checking (S-067), with what it's worth and what to do about it.
struct MoneyFinding: Identifiable {
    enum Kind { case priceRise, regular, chargedTwice, doubleCover, deduction, pillar3a, repair, afterEnd }

    /// What its button does. Persistent ids, as a row can outlive its entry for a moment.
    enum Action {
        case cancelPolicy(PersistentIdentifier), cancelContract(PersistentIdentifier)
        case cancelUnknown(String)
        case refund(amount: Decimal, from: String, paidOn: Day)
        case claim(PersistentIdentifier, paid: Decimal, on: Day)
        case move(PersistentIdentifier, to: String)
        case endEntry(PersistentIdentifier, on: Day)
        case payPillar3a
        case none
    }

    /// Stable, so Not a Problem holds; names the amount, so the next price rise shows again.
    let id: String
    let kind: Kind
    let title: String
    let detail: String
    /// Francs a year, or once; nil when Keystone can't put a figure on it.
    let amount: Decimal?
    let isYearly: Bool
    let action: Action
    /// The entry or policy it came from.
    let source: ItemLink?
    let member: Member?
}

extension AppModel {
    /// What is found now, the most money first, without those marked Not a Problem or being handled.
    func moneyFound(today: Day = .today) -> [MoneyFinding] {
        let hidden = Set(settings.dismissedFindings).union(handledCases.map(\.finding))
        return allFindings(today: today)
            .filter { !hidden.contains($0.id) && inView($0.member) }
            .sorted { ($0.amount ?? 0) > ($1.amount ?? 0) }
    }

    private func allFindings(today: Day) -> [MoneyFinding] {
        let ledger = ledger(today: today)
        let members = self.members
        func entry(_ charge: Charge) -> Entry { ledger.entries[charge.entry] }
        func memberIndex(_ member: Member?) -> Int? { member.flatMap { m in members.firstIndex { $0 === m } } }
        let charges = Schedule.expand(ledger.records.filter { $0.kind == .expense && !$0.isDebtPayment },
                                      from: today.adding(months: -24), to: today).compactMap { time -> Charge? in
            guard time.entry.id < ledger.entries.count else { return nil }
            let entry = ledger.entries[time.entry.id]
            return Charge(entry: time.entry.id, text: entry.summary, category: entry.category, amount: time.amount, date: time.date,
                          member: memberIndex(entry.member), isPlanned: entry.recurrence.isRecurring, bankReference: entry.bankReference ?? "")
        }
        return priceRises(charges, entry: entry, today: today)
            + regulars(charges, entry: entry, today: today)
            + doubleCharges(charges, entry: entry, today: today)
            + doubleCover(memberIndex: memberIndex, today: today)
            + deductions(today: today)
            + repairs(today: today)
            + endedButPaid(today: today)
    }

    private func priceRises(_ charges: [Charge], entry: (Charge) -> Entry, today: Day) -> [MoneyFinding] {
        MoneyFinder.priceRises(charges, today: today).map { rise in
            let entry = entry(rise.latest)
            let words = MoneyFinder.payee(entry.summary).split(separator: " ")
            func pays(_ provider: String) -> Bool { MoneyFinder.payee(provider).split(separator: " ").first.map(words.contains) ?? false }
            var action = MoneyFinding.Action.none
            if let policy = policies.first(where: { $0.premiumEntry === entry }), canCancel(policy), openCase(for: policy) == nil {
                action = .cancelPolicy(policy.persistentModelID)
            } else if let contract = contracts.first(where: { $0.costEntry === entry }) ?? contracts.first(where: { pays($0.provider) }),
                      contract.kind != .rent, canCancel(contract), openCase(for: contract) == nil {
                action = .cancelContract(contract.persistentModelID)
            } else if entry.category == "Subscriptions" {
                action = .cancelUnknown(entry.summary)
            }
            let before = Money.text(rise.before, cents: true), now = Money.text(rise.latest.amount, cents: true)
            return MoneyFinding(id: "price:\(MoneyFinder.payee(entry.summary)):\(rise.latest.amount)", kind: .priceRise,
                                title: String(localized: "\(entry.summary) costs more"),
                                detail: String(localized: "From \(before) to \(now) since \(Formats.monthYear(rise.since))"),
                                amount: rise.yearly, isYearly: true, action: action,
                                source: .entry(entry.persistentModelID), member: entry.member)
        }
    }

    private func regulars(_ charges: [Charge], entry: (Charge) -> Entry, today: Day) -> [MoneyFinding] {
        let recurring = fetch(Entry.self).filter(\.recurrence.isRecurring).map(\.summary)
        let known = recurring + contracts.map(\.provider) + policies.map(\.insurer) + fetch(Debt.self).map(\.name)
        return MoneyFinder.unplannedRegular(charges, known: known, today: today).map { found in
            let entry = entry(found.latest)
            return MoneyFinding(id: "regular:\(MoneyFinder.payee(entry.summary))", kind: .regular,
                                title: String(localized: "\(entry.summary) charges you every month"),
                                detail: String(localized: "\(Money.text(found.latest.amount, cents: true)) a month, \(found.times) times so far. Still using it?"),
                                amount: found.yearly, isYearly: true, action: .cancelUnknown(entry.summary),
                                source: .entry(entry.persistentModelID), member: entry.member)
        }
    }

    private func doubleCharges(_ charges: [Charge], entry: (Charge) -> Entry, today: Day) -> [MoneyFinding] {
        MoneyFinder.chargedTwice(charges, today: today).map { pair in
            let entry = entry(pair.second)
            let days = pair.first.date == pair.second.date ? Formats.date(pair.second.date)
                : String(localized: "\(Formats.date(pair.first.date)) and \(Formats.date(pair.second.date))")
            return MoneyFinding(id: "twice:\(entry.uuid.uuidString)", kind: .chargedTwice,
                                title: String(localized: "\(entry.summary) was charged twice"),
                                detail: String(localized: "\(Money.text(pair.second.amount, cents: true)) each, on \(days)"),
                                amount: pair.second.amount, isYearly: false,
                                action: .refund(amount: pair.second.amount, from: entry.summary, paidOn: pair.second.date),
                                source: .entry(entry.persistentModelID), member: entry.member)
        }
    }

    private func doubleCover(memberIndex: (Member?) -> Int?, today: Day) -> [MoneyFinding] {
        // One that is ending anyway is dealt with.
        let running = policies.filter { $0.renews && openCase(for: $0) == nil }
        let facts = running.map { CoverFacts(kind: $0.kind, member: memberIndex($0.member), yearlyPremium: $0.yearlyPremium) }
        return MoneyFinder.doubleCover(facts).map { pair in
            let extra = running[pair.extra], other = running[pair.other]
            return MoneyFinding(id: "cover:\(extra.uuid.uuidString):\(other.uuid.uuidString)", kind: .doubleCover,
                                title: String(localized: "\(extra.insurer) and \(other.insurer) cover the same thing"),
                                detail: String(localized: "\(String(localized: extra.kind.title)) may already be in your \(String(localized: other.kind.title)). Compare both policies first."),
                                amount: extra.yearlyPremium > 0 ? extra.yearlyPremium : nil, isYearly: true,
                                action: .cancelPolicy(extra.persistentModelID), source: .policy(extra.persistentModelID), member: extra.member)
        }
    }

    /// The household's average tax rate, from the estimate; nil without an assessment or a rate.
    private func averageTaxRate(_ year: Int) -> Decimal? {
        guard let estimate = taxEstimate(year), estimate.taxable > 0 else { return nil }
        return estimate.total / estimate.taxable
    }

    private func deductions(today: Day) -> [MoneyFinding] {
        let rate = averageTaxRate(today.year)
        func worth(_ amount: Decimal) -> Decimal? { rate.map { var value = amount * $0, whole = Decimal(); NSDecimalRound(&whole, &value, 0, .down); return whole } }
        let from = Day(today.year - 1, 1, 1)
        let booked = fetch(Entry.self).filter { $0.kind == .expense && !$0.recurrence.isRecurring && $0.date >= from && $0.date <= today }
        var found: [MoneyFinding] = booked.compactMap { entry in
            guard let category = MoneyFinder.missedDeduction(text: entry.summary, category: entry.category) else { return nil }
            if category == "Donations" {
                let year = booked.filter { $0.date.year == entry.date.year && ($0.category == "Donations"
                    || MoneyFinder.missedDeduction(text: $0.summary, category: $0.category) == "Donations") }
                guard year.reduce(0, { $0 + $1.amount }) >= MoneyFinder.donationMinimum else { return nil }
            }
            return MoneyFinding(id: "deduct:\(entry.uuid.uuidString)", kind: .deduction,
                                title: String(localized: "\(entry.summary) may be deductible"),
                                detail: String(localized: "\(Money.text(entry.amount, cents: true)) in \(String(entry.date.year)), not under \(Categories.display(category)) yet, so it isn’t in your tax figures"),
                                amount: worth(entry.amount), isYearly: false, action: .move(entry.persistentModelID, to: category),
                                source: .entry(entry.persistentModelID), member: entry.member)
        }
        // Pillar 3a counts only if it is paid in by 31 December: worth a look in the last quarter.
        if today.month >= 10 {
            found += pillar3aYear(today: today).filter { $0.roomLeft >= 100 }.map { year in
                MoneyFinding(id: "pillar3a:\(today.year):\(year.member.uuid.uuidString)", kind: .pillar3a,
                             title: String(localized: "\(year.member.name) can still pay \(Money.text(year.roomLeft)) into pillar 3a"),
                             detail: String(localized: "It lowers this year’s tax if it arrives by 31 December"),
                             amount: worth(year.roomLeft), isYearly: false, action: .payPillar3a, source: nil, member: year.member)
            }
        }
        return found
    }

    private func repairs(today: Day) -> [MoneyFinding] {
        let entries = fetch(Entry.self).filter { $0.kind == .expense && !$0.recurrence.isRecurring && $0.date <= today && $0.date >= today.adding(months: -24) }
        return warranties.flatMap { warranty in
            entries.filter {
                MoneyFinder.isRepair(text: $0.summary, date: $0.date, of: warranty.item, purchased: warranty.purchased, months: warranty.months)
            }.map { entry in
                MoneyFinding(id: "repair:\(entry.uuid.uuidString)", kind: .repair,
                             title: String(localized: "\(entry.summary) was still under warranty"),
                             detail: String(localized: "You paid on \(Formats.date(entry.date)); the warranty ran until \(Formats.date(warranty.until))"),
                             amount: entry.amount, isYearly: false,
                             action: .claim(warranty.persistentModelID, paid: entry.amount, on: entry.date),
                             source: .entry(entry.persistentModelID), member: warranty.member)
            }
        }
    }

    private func endedButPaid(today: Day) -> [MoneyFinding] {
        func finding(_ name: String, _ end: Day?, _ renews: Bool, _ entry: Entry?, _ member: Member?) -> MoneyFinding? {
            guard let entry, let end, MoneyFinder.paidAfterEnd(termEnd: end, renews: renews, costEnd: entry.endDate,
                                                               recurrence: entry.recurrence, today: today) else { return nil }
            return MoneyFinding(id: "ended:\(entry.uuid.uuidString):\(end)", kind: .afterEnd,
                                title: String(localized: "\(name) has ended, but its payment goes on"),
                                detail: String(localized: "Ended on \(Formats.date(end)). Check that the bank no longer pays it."),
                                amount: Premiums.yearly(entry.amount, every: entry.recurrence), isYearly: true,
                                action: .endEntry(entry.persistentModelID, on: end), source: .entry(entry.persistentModelID), member: member)
        }
        return contracts.compactMap { finding($0.provider, $0.termEnd, $0.renews, $0.costEntry, $0.member) }
            + policies.compactMap { finding($0.insurer, $0.termEnd, $0.renews, $0.premiumEntry, $0.member) }
    }

    // MARK: Acting

    func act(on found: MoneyFinding) {
        switch found.action {
        case .cancelPolicy(let id):
            if let policy = context.model(for: id) as? InsurancePolicy { cancel(policy, finding: found.id) }
        case .cancelContract(let id):
            if let contract = contract(id) { cancel(contract, finding: found.id) }
        case .cancelUnknown(let name):
            cancelUnknown(recipient: name, member: found.member, finding: found.id)
        case .refund(let amount, let recipient, let day):
            askForMoneyBack(amount, from: recipient, about: recipient, paidOn: day, member: found.member, finding: found.id)
        case .claim(let id, let paid, let day):
            if let warranty = context.model(for: id) as? Warranty { claim(on: warranty, paid: paid, paidOn: day, finding: found.id) }
        case .move(let id, let category):
            guard let entry = entry(id) else { return }
            let old = entry.category
            entry.category = category
            save()
            registerUndo(String(localized: "Change Category"),
                         notice: String(localized: "Moved “\(entry.summary)” to \(Categories.display(category))")) { model in
                (model.live(id) as Entry?)?.category = old
                model.save()
                model.notice = nil
            }
        case .endEntry(let id, let day):
            guard let entry = entry(id) else { return }
            let undo = stop(entry, on: day)
            save()
            registerUndo(String(localized: "End Payment"), notice: String(localized: "“\(entry.summary)” ends on \(Formats.date(day))")) { model in
                undo(model)
                model.save()
                model.notice = nil
            }
        case .payPillar3a: show(.pensionAccounts)
        case .none: if let source = found.source { open(source) }
        }
    }

    /// Not a Problem: this one stays away for good, with Undo.
    func dismiss(_ found: MoneyFinding) {
        let id = found.id
        settings.dismissedFindings.append(id)
        save()
        registerUndo(String(localized: "Not a Problem"), notice: String(localized: "Won’t show “\(found.title)” again")) { model in
            model.settings.dismissedFindings.removeAll { $0 == id }
            model.save()
            model.notice = nil
        }
    }

    func bringBackFindings() {
        let old = settings.dismissedFindings
        settings.dismissedFindings = []
        save()
        registerUndo(String(localized: "Show All Again"), notice: String(localized: "Everything found shows again")) { model in
            model.settings.dismissedFindings = old
            model.save()
            model.notice = nil
        }
    }

    /// "CHF 412 a year and CHF 149 once"; empty when nothing has a figure.
    nonisolated static func moneyFoundTotal(_ found: [(amount: Decimal?, isYearly: Bool)]) -> String {
        let yearly = found.filter(\.isYearly).reduce(Decimal(0)) { $0 + ($1.amount ?? 0) }
        let once = found.filter { !$0.isYearly }.reduce(Decimal(0)) { $0 + ($1.amount ?? 0) }
        switch (yearly > 0, once > 0) {
        case (true, true): return String(localized: "\(Money.text(yearly)) a year and \(Money.text(once)) once")
        case (true, false): return String(localized: "\(Money.text(yearly)) a year")
        case (false, true): return String(localized: "\(Money.text(once)) once")
        case (false, false): return ""
        }
    }
}

extension MoneyFinding {
    var symbol: String {
        switch kind {
        case .priceRise: "arrow.up.right"
        case .regular: "repeat"
        case .chargedTwice: "doc.on.doc"
        case .doubleCover: "umbrella"
        case .deduction: "building.columns"
        case .pillar3a: "shield.lefthalf.filled"
        case .repair: "wrench.and.screwdriver"
        case .afterEnd: "calendar.badge.exclamationmark"
        }
    }

    var actionTitle: String {
        switch action {
        case .cancelPolicy, .cancelContract, .cancelUnknown: String(localized: "Cancel It…")
        case .refund, .claim: String(localized: "Ask for It Back…")
        case .move(_, let category): String(localized: "Move to \(Categories.display(category))")
        case .endEntry: String(localized: "End the Payment")
        case .payPillar3a: String(localized: "Show Pillar 3a")
        case .none: String(localized: "Open")
        }
    }
}
