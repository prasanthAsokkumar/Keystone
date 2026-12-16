import SwiftData
import SwiftUI
import KeystoneKit

/// "Needs Your Attention" on the Overview (S-039): what to deal with now, each line with Open.
struct AttentionCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let _ = model.dataVersion // redraws after every save
        let lines = model.needsAttention()
        let hidden = model.hiddenAttention
        DashboardCard("Needs Your Attention") {
            if !model.isRestricted { filterMenu(hidden) }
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
            HandleButton(target: line.target)
            Button("Open") { model.open(line.target) }
                .help(String(localized: "Open “\(line.title)”"))
        }
        .padding(.vertical, Space.sm)
        .accessibilityElement(children: .combine)
    }
}

/// Does most of the job a line asks for (S-066): writes the letter, ticks the bill or task, refills the medicine.
private struct HandleButton: View {
    @Environment(AppModel.self) private var model
    let target: ItemLink

    var body: some View {
        switch target {
        case .policy(let id):
            if let policy: InsurancePolicy = model.live(id), model.canCancel(policy) {
                Button("Handle It") { model.cancel(policy) }.help("Write the cancellation letter")
            }
        case .contract(let id):
            if let contract = model.contract(id), model.canCancel(contract) {
                Button("Handle It") { model.cancel(contract) }.help("Write the cancellation letter")
            }
        case .document(let id):
            if let bill = model.document(id), bill.isOpenBill {
                Menu("Handle It") {
                    Button("Mark Paid") { model.markPaid([bill]) }
                    if !model.isRestricted { BillActions(bill: bill) }
                }
                .fixedSize()
            }
        case .warranty(let id):
            if !model.isRestricted, let warranty: Warranty = model.live(id) {
                Button("Handle It") { model.claim(on: warranty) }.help("Write a claim if something is wrong with it")
            }
        case .task(let id):
            if let task = model.task(id), !task.isDone { Button("Mark Done") { model.toggle(task) } }
        case .medicine(let id):
            if let medicine: Medicine = model.live(id), (medicine.packSize ?? 0) > 0 {
                Button("Refilled") { model.refill(medicine) }.help("Add one new pack to the stock")
            }
        case .handled(let id):
            if let handled = model.handledCase(id), handled.stage(today: .today) == .followUp, handled.answer == nil, model.possibleAnswer(to: handled) == nil {
                Button("Write a Reminder…") { model.chase(handled) }
            }
        default: EmptyView()
        }
    }
}

/// The letters a bill can need.
struct BillActions: View {
    @Environment(AppModel.self) private var model
    let bill: Document

    var body: some View {
        Button("Query the Bill…") { model.handle(bill, as: .disputeBill) }
        if !bill.hasInstalments { Button("Ask to Pay in Instalments…") { model.handle(bill, as: .instalments) } }
    }
}
