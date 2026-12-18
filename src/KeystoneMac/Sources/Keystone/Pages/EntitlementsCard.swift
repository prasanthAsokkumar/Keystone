import SwiftData
import SwiftUI
import KeystoneKit

/// Money You May Be Entitled To (S-081): benefits that fit the household's ages and often have to be asked for.
struct EntitlementsCard: View {
    @Environment(AppModel.self) private var model
    // Redraws when a member is added or something is checked.
    @Query private var members: [Member]
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        let open = model.openEntitlements()
        DashboardCard("Money You May Be Entitled To") {
            if !model.settings.entitlements.isEmpty {
                Button("Show All Again") { model.bringBackEntitlements() }
                    .help("Also show what you checked or what doesn’t apply")
            }
        } content: {
            if open.isEmpty {
                let next = model.nextEntitlementCheck()
                Text(next.map { String(localized: "All checked. The next one comes back on \(Formats.date($0)).") } ?? String(localized: "All checked."))
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(Array(open.enumerated()), id: \.element.id) { index, line in
                    if index > 0 { Divider() }
                    EntitlementRow(line: line)
                }
            }
            GuideNote("Chosen by the ages in your household; Keystone can’t tell whether you qualify. Read More opens the official page in your browser and sends nothing about you. A guide, not advice.")
        }
    }
}

private struct EntitlementRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let line: EntitlementLine

    var body: some View {
        HStack(spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(line.item.title).font(.body.weight(.medium))
                Text(line.detail).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Space.md)
            if let yearly = line.yearly {
                VStack(alignment: .trailing, spacing: Space.xs) {
                    Text("from \(Money.text(yearly))").monospacedDigit()
                    Text("a year").font(.callout).foregroundStyle(.secondary)
                }
                .fixedSize()
            }
            Button("Read More") { read() }
                .help("Open the official page in your browser")
                .accessibilityLabel("Read More: \(String(localized: line.item.title))")
            Button("Checked") { model.markChecked(line.item) }
                .help("Take it off the list until it is worth checking again")
                .accessibilityLabel("Checked: \(String(localized: line.item.title))")
            Menu { items } label: { Label("More", systemImage: "ellipsis").labelStyle(.iconOnly) }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.borderless)
                .fixedSize()
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .contextMenu { items }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var items: some View {
        Button("Read More") { read() }
        Button("Doesn’t Apply") { model.doesNotApply(line.item) }
    }

    private func read() {
        if let page = line.item.page { openURL(page) }
    }
}
