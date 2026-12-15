import SwiftData
import SwiftUI
import KeystoneKit

/// Handle It: the cases (S-066), and money worth checking (S-067).
struct HandleItPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tab = model.tab(of: .handleIt) ?? .inbox
        Group {
            switch tab {
            case .moneyFound: MoneyFoundTab()
            case .inbox: InboxTab()
            default: CasesTab()
            }
        }
        .navigationTitle("Handle It")
        .navigationSubtitle(Text(tab.title))
        .toolbar {
            ToolbarItem {
                Menu("New Case", systemImage: "plus") { HandleMenu() }
                    .help("Write a letter: cancel, query a bill, claim on a warranty…")
            }
        }
    }
}

private struct CasesTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let _ = model.dataVersion // redraws after every save
        let today = Day.today
        let cases = model.handledCases.filter { model.inView($0.member) }
        let yours = cases.filter { [.draft, .followUp].contains($0.stage(today: today)) }
        let waiting = cases.filter { $0.stage(today: today) == .waiting }
            .sorted { ($0.followUpOn ?? today) < ($1.followUpOn ?? today) }
        let done = cases.filter { !$0.isOpen }
        if cases.isEmpty {
            ContentUnavailableView {
                Label("No Cases", systemImage: "envelope")
            } description: {
                Text("Cancel a contract, query a bill or claim on a warranty. Keystone writes the letter and reminds you to chase the answer.")
            } actions: {
                Menu("New Case") { HandleMenu() }
                    .fixedSize()
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    if !yours.isEmpty { card("Waiting for You", yours, today: today).gridProbe("yours", area: "handleIt") }
                    if !waiting.isEmpty { card("Waiting for an Answer", waiting, today: today).gridProbe("waiting", area: "handleIt") }
                    if !done.isEmpty { card("Settled Cases", done, today: today).gridProbe("done", area: "handleIt") }
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("handleIt")
            }
        }
    }

    private func card(_ title: LocalizedStringKey, _ cases: [HandledCase], today: Day) -> some View {
        DashboardCard(title) {
            VStack(spacing: 0) {
                ForEach(Array(cases.enumerated()), id: \.element.id) { index, handled in
                    if index > 0 { Divider() }
                    CaseRow(handled: handled, today: today)
                }
            }
        }
    }
}

private struct CaseRow: View {
    @Environment(AppModel.self) private var model
    let handled: HandledCase
    let today: Day

    var body: some View {
        // Delete can take the case away while its row is still on screen; the list drops it a moment later.
        if handled.modelContext != nil, !handled.isDeleted { row }
    }

    private var row: some View {
        let stage = handled.stage(today: today)
        return HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: handled.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(handled.recipient.isEmpty ? handled.kind.title : handled.recipient).font(.body.weight(.medium))
                Text([handled.kind.title, handled.subject, handled.member?.name ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: Space.xs) {
                Text(handled.stageText(today: today)).foregroundStyle(stage == .followUp ? Tone.warning : .primary)
                if stage == .draft, let arriveBy = handled.arriveBy {
                    Text("Must arrive by \(Formats.date(arriveBy))").font(.callout).foregroundStyle(.secondary)
                }
            }
            Button(stage == .followUp && handled.answer == nil ? "Follow Up" : "Open") { model.open(handled) }
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.open(handled) }
        .contextMenu {
            Button("Open") { model.open(handled) }
            if handled.isOpen, handled.sentOn != nil { Button("Write a Reminder…") { model.chase(handled) } }
            if let letter = handled.letter {
                Button("Open Filed Letter") { model.open(letter) }.disabled(!model.filer.exists(letter.path))
            }
            Divider()
            Button("Delete", role: .destructive) { model.delete(handled) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Open") { model.open(handled) }
    }
}

/// Everything a letter can be written for: the toolbar's New Case and Item ▸ Handle It.
struct HandleMenu: View {
    @Environment(AppModel.self) private var model: AppModel?
    var given: AppModel?

    var body: some View {
        if let model = given ?? model {
            let _ = model.dataVersion
            let today = Day.today
            let policies = model.policies.filter { model.canCancel($0) }
            let contracts = model.contracts.filter { model.canCancel($0) }
            let bills = model.fetch(Document.self).filter(\.isOpenBill)
            let covered = model.warranties.filter { $0.until >= today }
            Menu("Cancel a Contract") {
                ForEach(policies) { policy in
                    Button(name(policy.insurer, String(localized: policy.kind.title), policy.member)) { model.cancel(policy) }
                }
                if !policies.isEmpty, !contracts.isEmpty { Divider() }
                ForEach(contracts) { contract in
                    Button(name(contract.provider, String(localized: contract.kind.title), contract.member)) { model.cancel(contract) }
                }
                if !policies.isEmpty || !contracts.isEmpty { Divider() }
                Button("Something Else…") { model.cancelUnknown(recipient: "", member: nil) }
            }
            Menu("Query a Bill") {
                ForEach(bills) { bill in Button(name(bill.sender, bill.title, nil)) { model.handle(bill, as: .disputeBill) } }
            }
            .disabled(bills.isEmpty)
            Menu("Pay in Instalments") {
                ForEach(bills.filter { !$0.hasInstalments }) { bill in
                    Button(name(bill.sender, bill.title, nil)) { model.handle(bill, as: .instalments) }
                }
            }
            .disabled(bills.allSatisfy(\.hasInstalments))
            Menu("Claim on a Warranty") {
                ForEach(covered) { item in Button(name(item.item, item.store, nil)) { model.claim(on: item) } }
            }
            .disabled(covered.isEmpty)
            Button("Ask for Money Back…") { model.askForMoneyBack() }
            Button("More Time for the Tax Return…") { model.askForMoreTaxTime() }
        }
    }

    private func name(_ first: String, _ second: String, _ member: Member?) -> String {
        [first, second, member?.name ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
