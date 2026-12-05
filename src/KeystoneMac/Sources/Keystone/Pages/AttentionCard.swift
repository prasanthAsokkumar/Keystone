import SwiftData
import SwiftUI
import KeystoneKit

/// "Needs Your Attention" on the Overview (S-039): what to deal with now, each line with Open.
struct AttentionCard: View {
    @Environment(AppModel.self) private var model
    // Read so the card redraws when any of its sources change.
    @Query private var documents: [Document]
    @Query private var tasks: [TaskItem]
    @Query private var appointments: [Appointment]
    @Query private var medicines: [Medicine]
    @Query private var leaves: [SickLeave]
    @Query private var policies: [InsurancePolicy]
    @Query private var contracts: [Contract]
    @Query private var dates: [ImportantDate]
    @Query private var warranties: [Warranty]
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        let _ = (documents.count, tasks.count, appointments.count, medicines.count, leaves.count, policies.count,
                 contracts.count, dates.count, warranties.count, settings.first?.hiddenAttention)
        let lines = model.needsAttention()
        let hidden = model.hiddenAttention
        DashboardCard("Needs Your Attention") {
            filterMenu(hidden)
        } content: {
            Text(summary(lines.count, hidden: hidden.count))
                .foregroundStyle(.secondary)
            if !lines.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        if index > 0 { Divider() }
                        AttentionRow(line: line)
                    }
                }
            }
        }
    }

    private func summary(_ count: Int, hidden: Int) -> String {
        if count == 0 {
            return hidden == 0 ? String(localized: "All clear: nothing needs your attention right now.")
                               : String(localized: "All clear in what you show here.")
        }
        return count == 1 ? String(localized: "1 thing needs your attention") : String(localized: "\(count) things need your attention")
    }

    private func filterMenu(_ hidden: Set<AttentionKind>) -> some View {
        Menu {
            Section("Show") {
                ForEach(AttentionKind.allCases, id: \.self) { kind in
                    Toggle(kind.title, isOn: Binding(get: { !hidden.contains(kind) },
                                                     set: { model.setAttention(kind, shown: $0) }))
                }
            }
        } label: {
            Label("Show", systemImage: hidden.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Choose what shows here")
    }
}

private struct AttentionRow: View {
    @Environment(AppModel.self) private var model
    let line: AttentionLine

    var body: some View {
        HStack(alignment: .center, spacing: Space.md) {
            Image(systemName: line.kind.symbol)
                .foregroundStyle(line.isUrgent ? Tone.negative : .secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: 0) {
                Text(line.title)
                    .foregroundStyle(line.isUrgent ? Tone.negative : .primary)
                if !line.detail.isEmpty {
                    Text(line.detail).font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Space.md)
            Button("Open") { model.open(line.target) }
                .help(String(localized: "Open “\(line.title)”"))
        }
        .padding(.vertical, Space.sm)
        .accessibilityElement(children: .combine)
    }
}
