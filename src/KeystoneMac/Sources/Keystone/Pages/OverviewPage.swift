import SwiftData
import SwiftUI
import KeystoneKit

/// Overview: this week, what needs attention, and the household's money at a glance (S-007, S-038, S-039).
struct OverviewPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Query private var accounts: [Account]
    @Query private var entries: [Entry]
    @Query private var debts: [Debt]
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        // One ledger for every card: it reads all entries.
        let ledger = Ledger(accounts: accounts, entries: entries, debts: debts,
                            hidesDebtNames: settings.first?.hidesDebtNames ?? true,
                            financialYearStartMonth: settings.first?.financialYearStartMonth ?? 1)
        PageScroll {
            VStack(alignment: .leading, spacing: Space.xl) {
                SectionStack(page: .overview) { card($0, ledger: ledger) }
            }
            .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
            .padding(Space.margin)
            .gridArea("overview")
        }
        .navigationTitle("Overview")
        .navigationSubtitle(Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide)))
        .toolbar {
            ToolbarItem {
                Button("New Entry", systemImage: "plus") { model.newEntry() }
                    .help("Add an income, expense or transfer (Command-N)")
            }
        }
    }

    /// Each card by its key; nil when it has nothing to show.
    private func card(_ key: String, ledger: Ledger) -> AnyView? {
        if model.isRestricted, !LayoutPage.cardsForMembers.contains(key) { return nil }
        switch key {
        case "week": return AnyView(WeekCard().gridProbe("week", area: "overview"))
        case "attention": return AnyView(AttentionCard().gridProbe("attention", area: "overview"))
        case "moneyFound":
            _ = model.dataVersion
            let found = model.moneyFound()
            guard !found.isEmpty else { return nil }
            return AnyView(MoneyFoundCard(found: found).gridProbe("money-found", area: "overview"))
        case "money":
            if accounts.isEmpty {
                return AnyView(DashboardCard("Money") {
                    Text("Keystone shows your money once it knows the account your salary arrives in.")
                        .foregroundStyle(.secondary)
                    Button("Add Your First Account") { model.newAccount() }
                        .buttonStyle(.borderedProminent)
                }
                .gridProbe("money-empty", area: "overview"))
            }
            return AnyView(MoneyCard(ledger: ledger, openAccounts: openAccounts))
        case "spending":
            guard ledger.entries.contains(where: { $0.kind == .expense }) else { return nil }
            return AnyView(SpendingCard(ledger: ledger).gridProbe("spending", area: "overview"))
        case "pillar3a":
            guard let suggestion = model.monthEndPillar3a() else { return nil }
            return AnyView(MonthEndPillar3aCard(member: suggestion.member, amount: suggestion.amount, leftOver: suggestion.leftOver)
                .gridProbe("pillar3a", area: "overview"))
        case "comingUp": return AnyView(ComingUpCard().gridProbe("coming-up", area: "overview"))
        case "cash":
            guard !accounts.isEmpty else { return nil }
            return AnyView(CashChartCard(summary: ledger.summary).gridProbe("cash-chart", area: "overview"))
        default: return nil
        }
    }

    private func openAccounts() {
        model.settingsTab = .accounts
        openSettings()
    }
}

/// The four money tiles: Cash Today, Money Lasts, this month, Saving this year.
private struct MoneyCard: View {
    @Environment(AppModel.self) private var model
    let ledger: Ledger
    let openAccounts: () -> Void

    var body: some View {
        let summary = ledger.summary
        let month = ledger.thisMonth
        VStack(alignment: .leading, spacing: Space.md) {
            SectionTitle("Money")
                .gridProbe("money-title", area: "overview")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Layout.tileMinWidth), spacing: Space.md, alignment: .top)],
                      alignment: .leading, spacing: Space.md) {
                Tile(title: "Cash Today", value: Money.text(ledger.cashToday),
                     negative: ledger.cashToday < 0, action: openAccounts) {
                    ForEach(ledger.accounts) { account in
                        let balance = ledger.balance(of: account)
                        LabeledContent(account.name) {
                            Text(Money.text(balance)).foregroundStyle(balance < 0 ? Tone.negative : .secondary)
                        }
                    }
                }
                Tile(title: "Money Lasts", value: summary.zeroCashDate.map(Formats.date) ?? String(localized: "Indefinitely"),
                     negative: summary.status == .critical, action: nil) {
                    StatusWord(status: summary.status)
                    if let months = summary.monthsWithoutIncome {
                        Text("Without income \(months, format: .number.precision(.fractionLength(1))) months")
                    }
                    if summary.zeroCashDate != nil, ledger.totalOverdraft > 0 {
                        if let date = ledger.zeroCashWithOverdraft {
                            Text("With your overdraft: until \(Formats.date(date))")
                        } else {
                            Text("Your overdraft would cover the gap")
                        }
                    }
                }
                Tile(title: LocalizedStringKey(Formats.monthName(ledger.today)), value: Money.signed(month.income - month.spending),
                     negative: month.income < month.spending, action: { model.sidebar = .transactions }) {
                    LabeledContent("In") { Text(Money.signed(month.income)).foregroundStyle(Tone.income) }
                    LabeledContent("Out") { Text(Money.text(month.spending)) }
                    LabeledContent("Still to come") { Text(Money.signed(month.toCome)) }
                }
                Tile(title: "Saving \(yearLabel(summary))", value: Money.signed(summary.yearSavings),
                     negative: summary.yearSavings < 0, action: nil) {
                    LabeledContent("So far") { Text(Money.signed(summary.yearSavedSoFar)) }
                    LabeledContent("Rest of the year") { Text(Money.signed(summary.yearExpectedRest)) }
                }
            }
            .unlessFolded()
        }
    }

    /// "2026" for a calendar year, "2026/27" for one that starts in another month.
    private func yearLabel(_ summary: RunwaySummary) -> String {
        let start = summary.yearStart.year
        return summary.yearStart.month == 1 ? String(start) : "\(start)/\(String(summary.yearEnd.year).suffix(2))"
    }
}

/// Healthy, Watch or Critical: always a word beside the colour.
struct StatusWord: View {
    let status: RunwaySummary.Status

    var body: some View {
        switch status {
        case .healthy: Label("Healthy", systemImage: "checkmark.circle.fill").foregroundStyle(Tone.income)
        case .watch: Label("Watch", systemImage: "exclamationmark.circle.fill").foregroundStyle(Tone.warning)
        case .critical: Label("Critical", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Tone.negative)
        }
    }
}

/// The month-end 3a suggestion: what is left this month, paid into 3a before the month ends (S-028).
private struct MonthEndPillar3aCard: View {
    @Environment(AppModel.self) private var model
    let member: Member
    let amount: Decimal
    let leftOver: Decimal

    var body: some View {
        DashboardCard("Left This Month") {
            HStack(alignment: .firstTextBaseline, spacing: Space.md) {
                Image(systemName: "banknote").foregroundStyle(.secondary).frame(width: Layout.rowIconWidth)
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("Pay \(Money.text(amount)) into \(member.name)’s 3a").font(.body.weight(.medium))
                    Text("\(Money.text(leftOver)) is left this month. Paid before the month ends, it lowers this year’s taxes.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button("Add Payment") { model.payIntoPillar3a(amount, for: member) }
                    .help("Adds a one-time Pillar 3a expense today")
            }
            GuideNote("A guide, not advice.")
        }
    }
}
