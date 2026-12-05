import SwiftData
import SwiftUI
import KeystoneKit

/// Overview: the household's money at a glance (S-007). More cards arrive with M3.
struct OverviewPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Query private var accounts: [Account]
    @Query private var entries: [Entry]
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        Group {
            if accounts.isEmpty {
                ContentUnavailableView {
                    Label("Add Your First Account", systemImage: "building.columns")
                } description: {
                    Text("Keystone shows your money once it knows the account your salary arrives in.")
                } actions: {
                    Button("Add Account") { model.newAccount() }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                ScrollView {
                    MoneyCard(ledger: Ledger(accounts: accounts, entries: entries,
                                             financialYearStartMonth: settings.first?.financialYearStartMonth ?? 1),
                              openAccounts: openAccounts)
                        .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                        .padding(Space.margin)
                        .gridArea("overview")
                }
            }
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
            Text("Money")
                .font(.headline)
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
        }
    }

    /// "2026" for a calendar year, "2026/27" for one that starts in another month.
    private func yearLabel(_ summary: RunwaySummary) -> String {
        let start = summary.yearStart.year
        return summary.yearStart.month == 1 ? String(start) : "\(start)/\(String(summary.yearEnd.year).suffix(2))"
    }
}

/// One money tile: a label, a headline figure, and a few lines under it.
private struct Tile<Lines: View>: View {
    let title: LocalizedStringKey
    let value: String
    let negative: Bool
    let action: (() -> Void)?
    @ViewBuilder let lines: Lines

    var body: some View {
        let content = VStack(alignment: .leading, spacing: Space.sm) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(negative ? Tone.negative : .primary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            VStack(alignment: .leading, spacing: Space.xs) { lines }
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: Layout.tileMinHeight, alignment: .topLeading)
        .card()
        .accessibilityElement(children: .combine)

        if let action {
            Button(action: action) { content.contentShape(.rect) }
                .buttonStyle(.plain)
                .hoverFill(cornerRadius: Radius.md)
        } else {
            content
        }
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
