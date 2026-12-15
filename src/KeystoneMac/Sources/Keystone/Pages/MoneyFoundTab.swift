import SwiftUI
import KeystoneKit

/// Money Found (S-067): things in the household's figures worth checking, each with one thing to do about it.
struct MoneyFoundTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let _ = model.dataVersion // redraws after every save
        let found = model.moneyFound()
        let hidden = model.settings.dismissedFindings.count
        if found.isEmpty {
            ContentUnavailableView {
                Label("Nothing Found", systemImage: "checkmark.circle")
            } description: {
                Text("Keystone looks for price rises, double charges, double cover and missed deductions. Bank statements show it the most.")
            } actions: {
                Button("Import Bank Statement…") { model.importStatement() }
                if hidden > 0 { Button("Show All Again") { model.bringBackFindings() } }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    DashboardCard("Worth Checking") {
                        if hidden > 0 {
                            Button("Show All Again") { model.bringBackFindings() }
                                .help("Also show what you marked as not a problem")
                        }
                    } content: {
                        let total = AppModel.moneyFoundTotal(found.map { ($0.amount, $0.isYearly) })
                        if !total.isEmpty {
                            VStack(alignment: .leading, spacing: Space.xs) {
                                Text(total).font(.title2.weight(.semibold).monospacedDigit())
                                Text("What these could be worth to you if they all turn out right.").foregroundStyle(.secondary)
                            }
                        }
                        MoneyFoundList(found: found)
                    }
                    .gridProbe("found", area: "moneyFound")
                    GuideNote("Found in your entries, policies and contracts on this Mac. Tax amounts use your average rate. A guide, not advice.")
                        .gridProbe("note", area: "moneyFound")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("moneyFound")
            }
        }
    }
}

struct MoneyFoundList: View {
    let found: [MoneyFinding]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(found.enumerated()), id: \.element.id) { index, one in
                if index > 0 { Divider() }
                FindingRow(found: one)
            }
        }
    }
}

private struct FindingRow: View {
    @Environment(AppModel.self) private var model
    let found: MoneyFinding

    var body: some View {
        HStack(alignment: .center, spacing: Space.md) {
            Image(systemName: found.symbol)
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(found.title).font(.body.weight(.medium))
                Text(found.detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: Space.md)
            if let amount = found.amount, amount > 0 {
                VStack(alignment: .trailing, spacing: Space.xs) {
                    Text(Money.text(amount)).monospacedDigit()
                    Text(found.isYearly ? "a year" : "once").font(.callout).foregroundStyle(.secondary)
                }
            }
            Button(found.actionTitle) { model.act(on: found) }
                .frame(minWidth: Layout.actionColumnWidth, alignment: .trailing)
            Menu {
                items
            } label: {
                Label("More", systemImage: "ellipsis").labelStyle(.iconOnly)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.borderless)
            .fixedSize()
            .help("Show where it comes from, or mark it as not a problem")
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .contextMenu { items }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var items: some View {
        if let source = found.source { Button("Show Where It Comes From") { model.open(source) } }
        Button("Not a Problem") { model.dismiss(found) }
    }
}

/// The Overview's short version: the total and the biggest two.
struct MoneyFoundCard: View {
    @Environment(AppModel.self) private var model
    let found: [MoneyFinding]

    var body: some View {
        DashboardCard("Money Found") {
            Button("Show All") { model.show(.moneyFound) }
        } content: {
            let total = AppModel.moneyFoundTotal(found.map { ($0.amount, $0.isYearly) })
            Text(total.isEmpty ? String(localized: "Worth checking") : String(localized: "Worth checking: \(total)"))
                .foregroundStyle(.secondary)
            MoneyFoundList(found: Array(found.prefix(2)))
        }
    }
}
