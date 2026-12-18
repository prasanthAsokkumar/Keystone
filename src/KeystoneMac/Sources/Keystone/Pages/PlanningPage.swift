import SwiftData
import SwiftUI
import KeystoneKit

/// Planning: the big bills reserve (S-079), savings goals and the emergency fund (S-030), and what-if scenarios (S-059).
struct PlanningPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tab = model.tab(of: .planning) ?? .goals
        Group {
            switch tab {
            case .whatIf: WhatIfTab()
            default: GoalsTab()
            }
        }
        .navigationTitle("Planning")
        .navigationSubtitle(Text(tab.title))
    }
}

private struct GoalsTab: View {
    @Environment(AppModel.self) private var model
    @Query private var goals: [SavingsGoal]
    // Balances move with entries, so the page redraws when they change.
    @Query private var entries: [Entry]

    var body: some View {
        let ordered = model.sorted(goals, list: .goals, options: SortOptions.goals)
        let reserve = model.billReserve()
        if ordered.isEmpty && reserve.plan.bills.isEmpty {
            ContentUnavailableView {
                Label("No Savings Goals", systemImage: "target")
            } description: {
                Text("Save towards something, or keep an emergency fund.")
            } actions: {
                Button("Add Goal") { model.newGoal() }
                Button("Add Emergency Fund") { model.newEmergencyFund() }
            }
        } else {
            let ledger = model.ledger()
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    BillReserveCard(reserve: reserve)
                        .gridProbe("reserve", area: "planning")
                    EmergencyFundCard(living: ledger.summary.livingCostsPerMonth)
                        .gridProbe("emergency", area: "planning")
                    DashboardCard("Savings Goals") {
                        if ordered.count > 1 { SortMenu(list: .goals, options: SortOptions.goals) }
                        Button("Add Goal", systemImage: "plus") { model.newGoal() }
                            .help("Add a savings goal (File ▸ New ▸ Savings Goal…)")
                    } content: {
                        if ordered.isEmpty { Text("Save towards something, or keep an emergency fund.").foregroundStyle(.secondary) }
                        VStack(spacing: 0) {
                            ForEach(Array(ordered.enumerated()), id: \.element.id) { index, goal in
                                if index > 0 { Divider() }
                                GoalRow(goal: goal, progress: model.progress(of: goal, ledger: ledger))
                                    .reorderable(goal, in: ordered, when: model.listSort(.goals) == nil)
                            }
                        }
                    }
                    .gridProbe("goals", area: "planning")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("planning")
            }
        }
    }
}

/// "3 months of living costs is CHF …", with a one-click goal for it.
private struct EmergencyFundCard: View {
    @Environment(AppModel.self) private var model
    let living: Decimal

    var body: some View {
        DashboardCard("Emergency Fund") {
            Button("Add Emergency Fund") { model.newEmergencyFund() }
                .disabled(living <= 0)
        } content: {
            Text(living > 0
                 ? "3 months of living costs is \(Money.text(GoalProgress.emergencyFund(livingCostsPerMonth: living))), at \(Money.text(living)) a month."
                 : "Add your regular spending to see what 3 months of living costs come to.")
                .foregroundStyle(.secondary)
            GuideNote("Three months of living costs is the usual advice for money kept aside for surprises. A guide, not advice.")
        }
    }
}

private struct GoalRow: View {
    @Environment(AppModel.self) private var model
    let goal: SavingsGoal
    let progress: GoalProgress

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Space.md) {
                Image(systemName: progress.isReached ? "checkmark.circle.fill" : "target")
                    .foregroundStyle(progress.isReached ? Tone.income : .secondary)
                    .frame(width: Layout.rowIconWidth)
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(goal.name).font(.body.weight(.medium))
                    Text(goal.account.map { String(localized: "In \($0.name)") } ?? String(localized: "Tracked by hand"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(Money.text(progress.saved)) of \(Money.text(progress.target))")
                    .monospacedDigit()
            }
            ProgressView(value: progress.fraction)
                .tint(progress.isReached ? Tone.income : nil)
                .padding(.leading, Layout.rowIconWidth + Space.md)
                .accessibilityLabel("Saved")
            HStack(spacing: Space.md) {
                Text(planText).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if let transfer = goal.transfer {
                    Label("\(Money.text(transfer.amount)) a month planned", systemImage: "arrow.left.arrow.right")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else if model.canPlanTransfer(for: goal, progress: progress) {
                    Button("Save Monthly") { model.planTransfer(for: goal) }
                        .controlSize(.small)
                        .help("Add a monthly transfer into \(goal.account?.name ?? "") until \(goal.targetDate.map(Formats.date) ?? "")")
                }
            }
            .padding(.leading, Layout.rowIconWidth + Space.md)
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.edit(goal) }
        .contextMenu {
            Button("Edit") { model.edit(goal) }
            if model.canPlanTransfer(for: goal, progress: progress) {
                Button("Save Monthly") { model.planTransfer(for: goal) }
            }
            Divider()
            Button("Delete", role: .destructive) { model.delete([goal]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(goal) }
    }

    private var planText: String {
        if progress.isReached { return String(localized: "Reached") }
        if let monthly = progress.monthlyNeeded, let date = goal.targetDate {
            return String(localized: "\(Money.text(monthly)) a month until \(Formats.monthName(date)) \(String(date.year))")
        }
        return String(localized: "\(Money.text(progress.left)) to go")
    }
}
