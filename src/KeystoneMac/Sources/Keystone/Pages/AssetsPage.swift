import SwiftData
import SwiftUI
import KeystoneKit

/// Debts & Assets ▸ Assets: what everything is worth today and each asset's latest value (S-025).
struct AssetsTab: View {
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
        }
    }

    private func tiles(_ held: [Asset], today: Day) -> some View {
        let now = held.reduce(Decimal(0)) { $0 + $1.value(on: today) }
        // Only assets that already had a value a year ago, so a newly added one doesn't count as growth.
        let yearAgoDay = today.adding(years: -1)
        let comparable = held.filter { AssetValues.value(on: yearAgoDay, in: $0.valueLines) != nil }
        let change = comparable.reduce(Decimal(0)) { $0 + $1.value(on: today) - $1.value(on: yearAgoDay) }
        let stale = held.filter { AssetValues.isStale(lastDate: $0.latest?.date, today: today) }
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
                    if let latest {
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
