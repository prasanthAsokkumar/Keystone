import SwiftData
import SwiftUI
import KeystoneKit

/// Debts & Assets: debts (S-023, S-024), assets (S-025) and net worth (S-026), one tab each.
struct DebtsAndAssetsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tab = model.tab(of: .debtsAndAssets) ?? .debts
        Group {
            switch tab {
            case .debts: DebtsTab()
            default: PlaceholderPage(place: .debtsAndAssets, tab: tab)
            }
        }
        .navigationTitle("Debts & Assets")
        .navigationSubtitle(Text(tab.title))
        .toolbar {
            ToolbarItem {
                Button("Add Debt", systemImage: "plus") { model.newDebt() }
                    .help("Add a loan or other debt")
            }
        }
    }
}

/// What is owed, next month's payments, when the household is debt-free, and one card per debt.
private struct DebtsTab: View {
    @Environment(AppModel.self) private var model
    @Query private var debts: [Debt]

    var body: some View {
        let today = Day.today
        let ordered = debts.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }
        let plans = ordered.map { ($0, $0.plan) }
        if ordered.isEmpty {
            ContentUnavailableView {
                Label("No Debts", systemImage: "creditcard")
            } description: {
                Text("Loans count in your net worth and in how long the money lasts.")
            } actions: {
                Button("Add Debt") { model.newDebt() }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    tiles(plans, today: today)
                        .gridProbe("tiles", area: "debts")
                    VStack(alignment: .leading, spacing: Space.md) {
                        ForEach(plans, id: \.0.id) { debt, plan in
                            DebtCard(debt: debt, plan: plan, today: today)
                        }
                    }
                    .gridProbe("debts", area: "debts")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("debts")
            }
        }
    }

    private func tiles(_ plans: [(Debt, DebtPlan)], today: Day) -> some View {
        let owed = plans.reduce(Decimal(0)) { $0 + $1.1.owed(on: today) }
        let nextMonth = today.monthStart.adding(months: 1)
        let monthEnd = nextMonth.adding(months: 1).adding(days: -1)
        let payments = plans.flatMap(\.1.steps).filter { !$0.isExtra && $0.date >= nextMonth && $0.date <= monthEnd }
        let freeBy = plans.allSatisfy(\.1.paysOff) ? plans.compactMap(\.1.payoffDate).max() : nil
        let interest = plans.filter { !$0.1.isOpenEnded }.reduce(Decimal(0)) { $0 + $1.1.interest(after: today) }
        return TileGrid {
            Tile(title: "Still Owed", value: Money.text(owed), negative: false, action: nil) {
                Text("\(plans.count) debts")
            }
            Tile(title: "Payments Next Month", value: Money.text(payments.reduce(0) { $0 + $1.payment }), negative: false, action: nil) {
                Text(nextMonth.date().formatted(.dateTime.month(.wide).year()))
            }
            Tile(title: "Debt-Free By", value: freeBy.map(Formats.date) ?? String(localized: "Not yet planned"), negative: false, action: nil) {
                if freeBy == nil { Text("A debt has no end in its plan.") }
            }
            Tile(title: "Interest Still to Pay", value: Money.text(interest), negative: false, action: nil) {
                if plans.contains(where: \.1.isOpenEnded) { Text("Plus interest-only debts until repaid") }
            }
        }
    }
}

/// One debt: its terms, how much is paid back, and when it ends.
private struct DebtCard: View {
    @Environment(AppModel.self) private var model
    let debt: Debt
    let plan: DebtPlan
    let today: Day

    var body: some View {
        let owed = plan.owed(on: today)
        let borrowed = debt.terms.totalBorrowed
        let paid = max(borrowed - owed, 0)
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(debt.name).font(.headline)
                    Text(termsLine).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Text(Money.exact(owed)).font(.title3.weight(.semibold).monospacedDigit())
            }
            ProgressView(value: borrowed > 0 ? (paid / borrowed).double : 0)
                .accessibilityLabel("Paid back")
                .accessibilityValue("\(Money.text(paid)) of \(Money.text(borrowed))")
            HStack(alignment: .firstTextBaseline) {
                Text("\(Money.text(paid)) of \(Money.text(borrowed)) paid back")
                Spacer()
                Text(endLine)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .card()
        .contentShape(.rect)
        .onTapGesture(count: 2) { model.edit(debt) }
        .contextMenu {
            Button("Edit") { model.edit(debt) }
            Button("Delete", role: .destructive) { model.delete([debt]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(debt) }
    }

    private var termsLine: String {
        let rate = debt.yearlyRate == 0 ? String(localized: "no interest") : String(localized: "\(debt.yearlyRate.formatted())% a year")
        switch debt.repayment {
        case .monthly: return String(localized: "\(Money.exact(debt.monthlyPayment)) a month · \(rate)")
        case .allAtOnce: return String(localized: "All at once on \(Formats.date(debt.firstPayment)) · \(rate)")
        case .interestOnly: return String(localized: "Interest only · \(rate)")
        }
    }

    private var endLine: String {
        if plan.isOpenEnded { return String(localized: "Interest until repaid") }
        guard let payoff = plan.payoffDate else { return String(localized: "Payments don’t cover the interest") }
        if payoff <= today { return String(localized: "Paid off") }
        let left = plan.payments(after: today)
        let interest = plan.interest(after: today)
        let base = left == 1 ? String(localized: "Paid off \(Formats.date(payoff)) · 1 payment left")
            : String(localized: "Paid off \(Formats.date(payoff)) · \(left) payments left")
        return interest > 0 ? base + " · " + String(localized: "\(Money.text(interest)) interest") : base
    }
}
