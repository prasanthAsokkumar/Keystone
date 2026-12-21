import SwiftUI
import KeystoneKit

/// Insurance and contracts with their numbers, for a call or a counter.
struct ContractsView: View {
    @Environment(PhoneStore.self) private var store

    var body: some View {
        let data = store.data
        NavigationStack {
            List {
                if !data.policies.isEmpty {
                    Section("Insurance") {
                        ForEach(data.policies) { policy in
                            AgreementRow(name: policy.insurer, kind: String(localized: policy.kind.title), symbol: policy.kind.symbol, number: policy.number,
                                         numberTitle: "Policy Number", owner: data.isAdmin ? policy.owner : nil, amount: policy.premium, every: policy.every, end: policy.termEnd, cancelBy: policy.cancelBy)
                        }
                    }
                }
                if !data.contracts.isEmpty {
                    Section("Contracts") {
                        ForEach(data.contracts) { contract in
                            AgreementRow(name: contract.provider, kind: String(localized: contract.kind.title), symbol: contract.kind.symbol, number: contract.number,
                                         numberTitle: "Customer Number", owner: data.isAdmin ? contract.owner : nil, amount: contract.cost, every: contract.every, end: contract.termEnd, cancelBy: contract.cancelBy)
                        }
                    }
                }
                if !data.policies.isEmpty || !data.contracts.isEmpty {
                    Text("Notice deadlines follow the terms entered on the Mac. A guide, not advice.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .overlay {
                if data.policies.isEmpty, data.contracts.isEmpty {
                    ContentUnavailableView("No Contracts", systemImage: "signature", description: Text("Insurance and contracts added on the Mac show here."))
                }
            }
            .navigationTitle("Contracts")
            .refreshable { await store.sync() }
            .phoneToolbar()
            .toolbar { PapersPicker(store: store) }
        }
    }
}

private struct AgreementRow: View {
    let name: String, kind: String, symbol: String, number: String
    let numberTitle: LocalizedStringKey
    let owner: String?
    let amount: Decimal
    let every: Recurrence
    let end: Day?, cancelBy: Day?

    var body: some View {
        DisclosureGroup {
            if !number.isEmpty { LabeledContent(numberTitle) { Text(number).textSelection(.enabled) } }
            if let end { LabeledContent("Term Ends", value: end.text) }
            if let cancelBy { LabeledContent("Cancel By", value: cancelBy.text) }
            if amount > 0 { LabeledContent("Cost", value: "\(Money.exact(amount)) \(every.per)") }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(.tint).frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                    Text([kind, owner].compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }
}
