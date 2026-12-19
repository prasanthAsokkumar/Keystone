import SwiftData
import SwiftUI
import KeystoneKit

/// Retirement: pension accounts per member with their latest statements (S-027); Plan for 65 (S-029).
struct RetirementPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tab = model.tab(of: .retirement) ?? .pensionAccounts
        Group {
            switch tab {
            case .pensionAccounts: PensionAccountsTab()
            case .planFor65: PlanFor65Tab()
            case .retireEarly: RetireEarlyTab()
            default: PlaceholderPage(place: .retirement, tab: tab)
            }
        }
        .navigationTitle("Retirement")
        .navigationSubtitle(Text(tab.title))
        .toolbar {
            ToolbarItem {
                Button("Add Pension Account", systemImage: "plus") { model.newPensionAccount() }
                    .help("Add an AHV, pension fund or 3a account")
            }
        }
    }
}

private struct PensionAccountsTab: View {
    @Environment(AppModel.self) private var model
    @Query private var accounts: [PensionAccount]
    @Query(sort: \Member.createdAt) private var members: [Member]

    var body: some View {
        let today = Day.today
        let ordered = accounts.filter { model.inView($0.member) }.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }
        if ordered.isEmpty {
            ContentUnavailableView {
                Label("No Pension Accounts", systemImage: "shield.lefthalf.filled")
            } description: {
                Text("Add the AHV, pension fund and 3a accounts from your yearly letters.")
            } actions: {
                Button("Add Pension Account") { model.newPensionAccount() }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    tiles(ordered, today: today)
                        .gridProbe("tiles", area: "retirement")
                    VStack(alignment: .leading, spacing: Space.md) {
                        ForEach(groups(ordered), id: \.title) { group in
                            DashboardCard(LocalizedStringKey(group.title)) {
                                Button("Add Account", systemImage: "plus") {
                                    model.newPensionAccount(member: group.member?.persistentModelID)
                                }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .help("Add a pension account for \(group.title)")
                            } content: {
                                VStack(spacing: 0) {
                                    ForEach(Array(group.accounts.enumerated()), id: \.element.id) { index, account in
                                        if index > 0 { Divider() }
                                        PensionRow(account: account, today: today)
                                    }
                                }
                            }
                        }
                    }
                    .gridProbe("members", area: "retirement")
                    Pillar3aCard()
                        .gridProbe("pillar3a", area: "retirement")
                    GuideNote("Figures come from your yearly letters. Projections assume you keep working until 65. A guide, not advice.")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("retirement")
            }
        }
    }

    /// One card per member, shared accounts last; grouped without a dictionary keyed by member.
    private func groups(_ accounts: [PensionAccount]) -> [(title: String, member: Member?, accounts: [PensionAccount])] {
        var result: [(title: String, member: Member?, accounts: [PensionAccount])] = members.compactMap { member in
            let own = accounts.filter { $0.member === member }
            return own.isEmpty ? nil : (member.name, member, own)
        }
        let shared = accounts.filter { $0.member == nil }
        if !shared.isEmpty { result.append((String(localized: "Household"), nil, shared)) }
        return result
    }

    private func tiles(_ accounts: [PensionAccount], today: Day) -> some View {
        let savings = RetirementSavings.total(accounts.map { ($0.pillar, $0.figures) }, on: today)
        let pension = accounts.compactMap { $0.latest?.projectedPension }.reduce(Decimal(0), +)
        let buyIn = accounts.filter { $0.pillar == .pensionFund }.compactMap { $0.latest?.buyInPotential }.reduce(Decimal(0), +)
        return TileGrid {
            Tile(title: "Retirement Savings", value: Money.text(savings), negative: false, action: nil) {
                Text("Latest statement of each account")
            }
            Tile(title: "Pension a Year from 65", value: Money.text(pension), negative: false, action: nil) {
                Text("AHV and pension funds, as projected")
                Text("A month: \(Money.text(pension / 12))")
            }
            Tile(title: "Buy-In Possible", value: Money.text(buyIn), negative: false, action: nil) {
                Text("Pension fund buy-ins lower your taxes")
            }
        }
    }
}

private struct PensionRow: View {
    @Environment(AppModel.self) private var model
    let account: PensionAccount
    let today: Day

    var body: some View {
        let latest = account.latest
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: account.pillar.symbol)
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(account.name).font(.body.weight(.medium))
                Text(account.pillar.title).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: Space.xs) {
                if let latest {
                    if account.pillar.hasSavings {
                        Text(Money.text(latest.balance)).monospacedDigit()
                    } else if let pension = latest.projectedPension {
                        Text("\(Money.text(pension)) a year").monospacedDigit()
                    }
                    let old = latest.date.adding(months: 15) < today
                    Text("Letter of \(Formats.date(latest.date))")
                        .font(.callout)
                        .foregroundStyle(old ? Tone.warning : .secondary)
                        .help(old ? "This letter is more than a year old: add this year’s." : "")
                } else {
                    Button("Add Statement…") { model.newStatement(for: account) }
                        .buttonStyle(.link)
                }
            }
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.edit(account) }
        .contextMenu {
            Button("Edit") { model.edit(account) }
            Button("Add Statement…") { model.newStatement(for: account) }
            Divider()
            Button("Delete", role: .destructive) { model.delete([account]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(account) }
    }
}

/// What each member paid into 3a this year against the legal limit (S-028).
struct Pillar3aCard: View {
    @Environment(AppModel.self) private var model
    @Query private var entries: [Entry]

    var body: some View {
        let _ = entries.count
        let today = Day.today
        let years = model.pillar3aYear(today: today).filter { model.mayRead($0.member) }
        if !years.isEmpty {
            DashboardCard("Pillar 3a in \(String(today.year))") {
                VStack(spacing: 0) {
                    ForEach(Array(years.enumerated()), id: \.offset) { index, year in
                        if index > 0 { Divider() }
                        row(year)
                    }
                }
                let withFund = Money.text(SwissPension.pillar3aLimit(year: today.year, hasPensionFund: true))
                let without = Money.text(SwissPension.pillar3aLimit(year: today.year, hasPensionFund: false))
                GuideNote("Limit: \(withFund) with a pension fund; without one, 20% of earned income up to \(without). A guide, not advice.")
            }
        }
    }

    private func row(_ year: Pillar3aYear) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(year.member.name).font(.body.weight(.medium))
                Spacer()
                Text("\(Money.text(year.paid + year.planned)) of \(Money.text(year.limit))").monospacedDigit()
            }
            ProgressView(value: year.limit > 0 ? min((year.paid + year.planned) / year.limit, 1).double : 0)
                .accessibilityLabel("Paid into 3a")
            HStack {
                Text(year.planned > 0 ? "Paid \(Money.text(year.paid)), \(Money.text(year.planned)) still planned" : "Paid \(Money.text(year.paid))")
                Spacer()
                Text(year.roomLeft > 0 ? "\(Money.text(year.roomLeft)) room left" : "Limit reached")
                    .foregroundStyle(year.roomLeft > 0 ? Color.secondary : Tone.income)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .padding(.vertical, Space.sm)
        .accessibilityElement(children: .combine)
    }
}
