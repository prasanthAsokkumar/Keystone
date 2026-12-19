import Foundation
import KeystoneKit

/// One person's basic health insurance and which deductible is the cheapest (S-085).
struct DeductibleLine: Identifiable {
    let policy: InsurancePolicy
    let isChild: Bool
    /// Medical costs of the last years with any recorded, newest first.
    let recorded: [(year: Int, costs: Decimal)]
    /// Entered by hand, or the average of what is recorded; nil when neither is there.
    let costs: Decimal?
    /// Nil without costs or without a deductible there is.
    let check: DeductibleCheck?
    let hasDeductible: Bool
    var id: UUID { policy.uuid }
    var name: String { policy.member?.name ?? policy.insurer }
}

extension AppModel {
    func deductibleLines(today: Day = .today) -> [DeductibleLine] {
        let policies = policies
        let insurers = policies.filter(\.kind.isHealth).map(\.insurer)
        let mine = policies.filter { $0.kind == .healthBasic && !$0.hasEnded(today: today) && inView($0.member) }
        guard !mine.isEmpty else { return [] }
        let papers = fetch(Document.self).filter { $0.kind.isPayable && ($0.amount ?? 0) > 0 && $0.date.year >= today.year - 2 && $0.date <= today }
        return mine.map { policy in
            let isChild = HealthCosts.isChild(birthDate: policy.member?.birthDate, in: today.year + 1)
            let own = papers.filter { $0.member === policy.member }
            let recorded = (0...2).map { today.year - $0 }.compactMap { year -> (Int, Decimal)? in
                let costs = medicalCosts(own.filter { $0.date.year == year }, insurers: insurers, deductible: policy.deductible ?? 0,
                                         isChild: HealthCosts.isChild(birthDate: policy.member?.birthDate, in: year))
                return costs > 0 ? (year, costs) : nil
            }
            let average = recorded.isEmpty ? nil : Self.rounded(recorded.reduce(Decimal(0)) { $0 + $1.1 } / Decimal(recorded.count), to: 10)
            let costs = policy.expectedCosts ?? average
            func check(_ costs: Decimal) -> DeductibleCheck? {
                DeductibleCheck(deductible: policy.deductible, yearlyPremium: policy.yearlyPremium, medicalCosts: costs, isChild: isChild)
            }
            return DeductibleLine(policy: policy, isChild: isChild, recorded: recorded, costs: costs, check: costs.flatMap(check),
                                  hasDeductible: check(0) != nil)
        }
    }

    /// A year's costs basic insurance counts: from the insurer's cost-sharing bills, or the bills of doctors and
    /// pharmacies when those come to more. They are never added up: the same treatment is in both.
    private func medicalCosts(_ papers: [Document], insurers: [String], deductible: Decimal, isChild: Bool) -> Decimal {
        let sharing = papers.filter { HealthCosts.isCostSharing(title: $0.title, sender: $0.sender, healthInsurers: insurers) }
        let bills = papers.filter { !$0.claimNotNeeded && isClaimable($0) && !HealthClaims.isDentalOrOptical(title: $0.title, sender: $0.sender) }
        func sum(_ papers: [Document]) -> Decimal { papers.reduce(0) { $0 + ($1.amount ?? 0) } }
        return max(DeductibleCheck.medicalCosts(fromCostSharing: sum(sharing), deductible: deductible, isChild: isChild), sum(bills))
    }

    static func rounded(_ value: Decimal, to step: Decimal) -> Decimal {
        var steps = value / step, whole = Decimal()
        NSDecimalRound(&whole, &steps, 0, .plain)
        return whole * step
    }

    /// Nil goes back to what the bills say.
    func setExpectedCosts(_ costs: Decimal?, for policy: InsurancePolicy) {
        guard policy.expectedCosts != costs else { return }
        policy.expectedCosts = costs
        save()
    }

    // MARK: Every autumn

    /// The year to check deductibles for now; nil outside the season or once checked.
    func deductibleSeason(today: Day = .today) -> Int? {
        let raises = deductibleLines(today: today).contains { line in line.check.map { $0.shouldChange && $0.best.deductible > $0.current.deductible } ?? false }
        return DeductibleCheck.season(today: today, raises: raises).flatMap { settings.deductiblesChecked < $0 ? $0 : nil }
    }

    func markDeductiblesChecked(for year: Int) {
        let old = settings.deductiblesChecked
        settings.deductiblesChecked = year
        save()
        registerUndo(String(localized: "Mark as Checked"), notice: String(localized: "Deductibles for \(String(year)) checked")) { model in
            model.settings.deductiblesChecked = old
            model.save()
            model.notice = nil
        }
    }

    func deductibleAttention(today: Day) -> AttentionLine? {
        guard let year = deductibleSeason(today: today) else { return nil }
        let lines = deductibleLines(today: today)
        guard !lines.isEmpty else { return nil }
        // In December only raising it is still possible.
        let changes = lines.compactMap { line in line.check.flatMap { check in
            check.shouldChange && (today.month < 12 || check.best.deductible > check.current.deductible) ? (line.name, check.saving) : nil
        } }
        let by = Day(today.year, today.month < 12 ? 11 : 12, today.month < 12 ? 30 : 31)
        let detail = changes.isEmpty ? String(localized: "Next year’s premiums are out: compare insurers too")
            : String(localized: "About \(Money.text(changes.reduce(Decimal(0)) { $0 + $1.1 })) less a year: \(changes.map(\.0).formatted(.list(type: .and)))")
        return AttentionLine(kind: .deadline, title: String(localized: "Check the deductibles for \(String(year)) by \(Formats.date(by))"),
                             detail: detail, isUrgent: by.dayNumber - today.dayNumber <= AttentionWindow.urgentNoticeDays, target: .deductibles)
    }
}
