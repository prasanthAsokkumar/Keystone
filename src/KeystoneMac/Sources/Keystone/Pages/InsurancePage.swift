import SwiftData
import SwiftUI
import KeystoneKit

/// Insurance: premiums, the next notice deadline, and every policy with its cancel-by date (S-017).
/// Health costs (S-018) and Your Cover (S-019) are cards on this page too.
struct InsurancePage: View {
    @Environment(AppModel.self) private var model
    @Query private var policies: [InsurancePolicy]

    private var ordered: [InsurancePolicy] { policies.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }

    var body: some View {
        let today = Day.today
        let active = ordered.filter { !$0.hasEnded(today: today) }
        PageScroll {
            VStack(alignment: .leading, spacing: Space.xl) {
                TileGrid {
                    Tile(title: "Premiums a Year", value: Money.text(active.reduce(Decimal(0)) { $0 + $1.yearlyPremium }),
                         negative: false, action: nil) {
                        Text("A month: \(Money.text(active.reduce(Decimal(0)) { $0 + $1.yearlyPremium } / 12))")
                        Text("\(active.count) policies")
                    }
                    nextDeadlineTile(active, today: today)
                }
                .gridProbe("tiles", area: "insurance")
                DashboardCard("Policies") {
                    if ordered.isEmpty {
                        Text("No policies yet. Add your health insurance first: it has a fixed deadline, 30 November.")
                            .foregroundStyle(.secondary)
                    } else {
                        policyList(ordered, today: today)
                    }
                }
                .gridProbe("policies", area: "insurance")
                InsuranceExtraCards()
            }
            .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
            .padding(Space.margin)
            .gridArea("insurance")
        }
        .navigationTitle("Insurance")
        .navigationSubtitle(Text("\(active.count) policies"))
        .toolbar {
            ToolbarItem {
                Button("Add Insurance", systemImage: "plus") { model.newPolicy() }
                    .help("Add an insurance policy")
            }
        }
    }

    private func nextDeadlineTile(_ policies: [InsurancePolicy], today: Day) -> some View {
        let next = policies.compactMap { policy in policy.nextDeadline(today: today).map { (policy, $0.cancelBy) } }
            .min { $0.1 < $1.1 }
        return Tile(title: "Next Notice Deadline", value: next.map { Formats.date($0.1) } ?? String(localized: "None"),
                    negative: false, action: next.map { found in { model.edit(found.0) } }) {
            if let next {
                Text("\(next.0.insurer), \(String(localized: next.0.kind.title))")
                Text(daysText(next.1, today: today))
            } else {
                Text("Add a term end to see when to cancel.")
            }
        }
    }

    private func daysText(_ day: Day, today: Day) -> String {
        let days = day.dayNumber - today.dayNumber
        return days == 0 ? String(localized: "Today") : String(localized: "In \(days) days")
    }

    private func policyList(_ policies: [InsurancePolicy], today: Day) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(policies.enumerated()), id: \.element.id) { index, policy in
                if index > 0 { Divider() }
                PolicyRow(policy: policy, today: today)
            }
        }
    }
}

/// One policy: insurer and type, member, premium, and when it renews or must be cancelled.
private struct PolicyRow: View {
    @Environment(AppModel.self) private var model
    let policy: InsurancePolicy
    let today: Day

    var body: some View {
        let deadline = policy.nextDeadline(today: today)
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: policy.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(policy.insurer).font(.body.weight(.medium))
                Text(policy.member.map { "\(String(localized: policy.kind.title)) · \($0.name)" } ?? String(localized: policy.kind.title))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: Space.xs) {
                Text("\(Money.exact(policy.premium)) \(policy.premiumRecurrence.per)").monospacedDigit()
                if policy.premiumRecurrence != .yearly {
                    Text("\(Money.text(policy.yearlyPremium)) a year").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            VStack(alignment: .trailing, spacing: Space.xs) {
                if policy.hasEnded(today: today) {
                    Text("Ended").foregroundStyle(.secondary)
                } else if let deadline {
                    let soon = deadline.cancelBy.dayNumber - today.dayNumber <= 60
                    Text("Cancel by \(Formats.date(deadline.cancelBy))")
                        .foregroundStyle(soon ? Tone.warning : .primary)
                    Text(policy.renews ? "Renews \(Formats.date(deadline.end.adding(days: 1)))" : "Ends \(Formats.date(deadline.end))")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("No term end").foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: Layout.deadlineColumnWidth, alignment: .trailing)
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.edit(policy) }
        .contextMenu {
            Button("Edit") { model.edit(policy) }
            Button("Delete", role: .destructive) { model.delete([policy]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(policy) }
    }
}

/// The cards under Policies: Health Costs (S-018) and Your Cover (S-019).
struct InsuranceExtraCards: View {
    var body: some View {
        HealthCostsCard()
            .gridProbe("health-costs", area: "insurance")
    }
}

/// Per person for a calendar year: health premiums, cost sharing, and how much more it can be (S-018).
struct HealthCostsCard: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @Query private var entries: [Entry]
    @Query private var documents: [Document]
    @Query private var policies: [InsurancePolicy]
    @State private var year = Day.today.year

    var body: some View {
        let rows = members.map { ($0, figures(for: $0)) }.filter { $0.1.total > 0 || $0.1.maximum != nil }
        DashboardCard("Health Costs") {
            HStack(spacing: Space.xs) {
                Button("Previous Year", systemImage: "chevron.left") { year -= 1 }
                Text(String(year)).monospacedDigit().frame(minWidth: Layout.yearLabelWidth)
                Button("Next Year", systemImage: "chevron.right") { year += 1 }
                    .disabled(year >= Day.today.year + 1)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        } content: {
            if rows.isEmpty {
                Text("Health premiums and cost-sharing bills of \(String(year)) show here per person.")
                    .foregroundStyle(.secondary)
            } else {
                Grid(alignment: .leading, horizontalSpacing: Space.lg, verticalSpacing: Space.sm) {
                    GridRow {
                        Text("Member")
                        Text("Premiums").gridColumnAlignment(.trailing)
                        Text("Cost Sharing").gridColumnAlignment(.trailing)
                        Text("Could Still Come").gridColumnAlignment(.trailing)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    Divider()
                    ForEach(rows, id: \.0.id) { member, person in
                        GridRow {
                            Text(member.name)
                            Text(Money.text(person.premiums)).monospacedDigit()
                            Text(Money.exact(person.costSharing)).monospacedDigit()
                            if let left = person.stillPossible, let maximum = person.maximum {
                                VStack(alignment: .trailing, spacing: Space.xs) {
                                    Text("up to \(Money.exact(left))").monospacedDigit()
                                    ProgressView(value: NSDecimalNumber(decimal: min(person.costSharing, maximum)).doubleValue,
                                                 total: max(NSDecimalNumber(decimal: maximum).doubleValue, 1))
                                        .frame(width: Layout.progressWidth)
                                        .accessibilityLabel("\(Money.exact(person.costSharing)) of at most \(Money.exact(maximum))")
                                }
                            } else {
                                Text("No deductible").foregroundStyle(.secondary)
                            }
                        }
                    }
                    Divider()
                    GridRow {
                        Text("Total").font(.body.weight(.semibold))
                        Text(Money.text(rows.reduce(Decimal(0)) { $0 + $1.1.premiums })).monospacedDigit().font(.body.weight(.semibold))
                        Text(Money.exact(rows.reduce(Decimal(0)) { $0 + $1.1.costSharing })).monospacedDigit().font(.body.weight(.semibold))
                        Text("")
                    }
                }
            }
            GuideNote("At most the deductible plus 10% of costs above it, capped at CHF 700 a year (children 350). A guide, not advice.")
        }
    }

    private func figures(for member: Member) -> HealthCosts.Person {
        let from = Day(year, 1, 1), to = Day(year, 12, 31)
        let premiums = entries.filter { $0.member === member && $0.kind == .expense && $0.category == "Health insurance" }
            .map { $0.total(from: from, to: to) }
        let insurers = policies.filter(\.kind.isHealth).map(\.insurer)
        let sharing = documents.filter { document in
            document.member === member && document.kind.isPayable && document.date.year == year
                && HealthCosts.isCostSharing(title: document.title, sender: document.sender, healthInsurers: insurers)
        }.compactMap(\.amount)
        let basic = policies.first { $0.member === member && $0.kind == .healthBasic }
        return HealthCosts.person(premiums: premiums, costSharing: sharing, deductible: basic?.deductible,
                                  isChild: HealthCosts.isChild(birthDate: member.birthDate, in: year))
    }
}
