import SwiftData
import SwiftUI
import KeystoneKit

/// Assets: what everything is worth today and each asset's latest value (S-025).
struct AssetsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        AssetsList()
            .navigationTitle("Assets")
            .toolbar {
                ToolbarItem {
                    Button("Add Asset", systemImage: "plus") { model.newAsset() }
                        .help("Add shares, property or something else of value")
                }
            }
    }
}

private struct AssetsList: View {
    @Environment(AppModel.self) private var model
    @Query private var assets: [Asset]

    var body: some View {
        let today = Day.today
        let ordered = model.sorted(assets.filter { model.inView($0.member) }, list: .assets, options: SortOptions.assets(today: today))
        let held = ordered.filter { $0.soldOn.map { $0 > today } ?? true }
        if ordered.isEmpty {
            ContentUnavailableView {
                Label("No Assets", systemImage: "chart.pie")
            } description: {
                Text("Shares, property and other things of value count in your net worth.")
            } actions: {
                Button("Add Asset") { model.newAsset() }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    tiles(held, today: today)
                        .gridProbe("tiles", area: "assets")
                    if !model.isRestricted {
                        LivePricesBar()
                            .gridProbe("prices", area: "assets")
                    }
                    DashboardCard("Your Assets") {
                        if ordered.count > 1 { SortMenu(list: .assets, options: SortOptions.assets(today: today)) }
                    } content: {
                        VStack(spacing: 0) {
                            ForEach(Array(ordered.enumerated()), id: \.element.id) { index, asset in
                                if index > 0 { Divider() }
                                AssetRow(asset: asset, today: today)
                                    .reorderable(asset, in: ordered, when: model.listSort(.assets) == nil)
                            }
                        }
                        GuideNote("For property, the tax return asks for the tax value, not the market value. A guide, not advice.")
                    }
                    .gridProbe("assets", area: "assets")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("assets")
            }
            // Opening the page brings the prices up to date (at most every 10 minutes).
            .task { await model.updatePrices(force: false) }
        }
    }

    private func tiles(_ held: [Asset], today: Day) -> some View {
        let now = held.reduce(Decimal(0)) { $0 + $1.value(on: today) }
        // Only assets that already had a value a year ago, so a newly added one doesn't count as growth.
        let yearAgoDay = today.adding(years: -1)
        let comparable = held.filter { AssetValues.value(on: yearAgoDay, in: $0.valueLines) != nil }
        let change = comparable.reduce(Decimal(0)) { $0 + $1.value(on: today) - $1.value(on: yearAgoDay) }
        let stale = held.filter { !model.followsPrice($0) && AssetValues.isStale(lastDate: $0.latest?.date, today: today) }
        return TileGrid {
            Tile(title: "Assets Today", value: Money.text(now), negative: false, action: nil) {
                if !comparable.isEmpty { Text("\(Money.signed(change)) in 12 months") }
                Text("\(held.count) assets")
            }
            Tile(title: "Values to Update", value: "\(stale.count)", negative: false,
                 action: stale.first.map { first in { model.edit(first) } }) {
                Text(stale.isEmpty ? String(localized: "Every value is less than a year old.")
                     : String(localized: "Last valued over a year ago."))
            }
        }
    }
}

private struct AssetRow: View {
    @Environment(AppModel.self) private var model
    let asset: Asset
    let today: Day

    var body: some View {
        let latest = asset.latest
        let change = AssetValues.change(asset.valueLines)
        let sold = asset.soldOn.map { $0 <= today } ?? false
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: asset.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(asset.name).font(.body.weight(.medium))
                let parts = [String(localized: asset.kind.title), asset.institution.isEmpty ? nil : asset.institution, asset.member?.name]
                    .compactMap(\.self)
                Text(parts.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: Space.xs) {
                if sold, let soldOn = asset.soldOn {
                    Text("Sold \(Formats.date(soldOn))").foregroundStyle(.secondary)
                } else {
                    Text(Money.text(latest?.value ?? 0)).monospacedDigit()
                }
                HStack(spacing: Space.xs) {
                    if let change, !sold {
                        Text(Money.signed(change)).foregroundStyle(change < 0 ? Tone.negative : Tone.income)
                    }
                    if model.followsPrice(asset), !sold, let at = asset.priceUpdatedAt {
                        Text(Self.priceTime(at, today: today))
                            .foregroundStyle(.secondary)
                            .help(asset.lastPrice.map { "\(Money.number($0)) \(asset.priceCurrency)" } ?? "")
                    } else if let latest {
                        let stale = AssetValues.isStale(lastDate: latest.date, today: today)
                        Label(Formats.date(latest.date), systemImage: "exclamationmark.triangle")
                            .labelStyle(StaleLabelStyle(stale: stale && !sold))
                            .foregroundStyle(stale && !sold ? Tone.warning : .secondary)
                            .help(stale && !sold ? "Valued over a year ago: time to look it up again." : "")
                    }
                }
                .font(.callout)
                .monospacedDigit()
            }
        }
        .padding(.vertical, Space.sm)
        .opacity(sold ? 0.6 : 1)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.edit(asset) }
        .contextMenu {
            Button("Edit") { model.edit(asset) }
            Button("Delete", role: .destructive) { model.delete([asset]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(asset) }
    }
}

extension AssetRow {
    /// "Price 17:30" today, "Price 4 Dec 2026" before.
    static func priceTime(_ at: Date, today: Day) -> String {
        Day(at) == today ? String(localized: "Price \(at.formatted(date: .omitted, time: .shortened))")
            : String(localized: "Price \(Formats.date(Day(at)))")
    }
}

/// Live prices: the switch, what the last fetch said, and Update Now.
private struct LivePricesBar: View {
    @Environment(AppModel.self) private var model
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        let on = settings.first?.livePrices ?? false
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Toggle("Live Prices", isOn: Binding { on } set: { model.setLivePrices($0) })
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Value shares, funds and crypto with a symbol at today’s price, from Yahoo Finance and CoinGecko. Only the symbols are sent.")
            if on {
                if model.fetchingPrices {
                    ProgressView().controlSize(.small)
                    Text("Updating prices…").foregroundStyle(.secondary)
                } else if let status = model.priceStatus {
                    Label(status, systemImage: model.priceProblem ? "exclamationmark.triangle" : "checkmark.circle")
                        .foregroundStyle(model.priceProblem ? Tone.warning : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: Space.sm)
                Button("Update Now") { Task { await model.updatePrices(force: true) } }
                    .disabled(model.fetchingPrices)
                    .help("Fetch today’s prices now")
            } else {
                Text("Off: values are what you enter.").foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .font(.callout)
    }
}

/// The warning icon shows only for a value over a year old.
private struct StaleLabelStyle: LabelStyle {
    let stale: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Space.xs) {
            if stale { configuration.icon }
            configuration.title
        }
    }
}
