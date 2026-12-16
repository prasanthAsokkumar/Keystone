import SwiftData
import SwiftUI
import KeystoneKit

/// Add Asset / Edit Asset, in the inspector (S-025).
struct AssetForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var nameFocused: Bool

    var body: some View {
        if let draft = model.assetForm {
            form(draft)
        }
    }

    private func form(_ draft: AssetDraft) -> some View {
        let binding = Binding { model.assetForm ?? draft } set: { model.assetForm = $0 }
        let asset = model.asset(draft.editing)
        return Form {
            Section(draft.editing == nil ? "Add Asset" : "Edit Asset") {
                TextField("Name", text: binding.name, prompt: Text("ETF, flat in Basel, car…"))
                    .focused($nameFocused)
                FormError(text: draft.nameError, shown: draft.showErrors)
                Picker("Type", selection: binding.kind) {
                    ForEach(AssetKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Member", selection: binding.member) {
                    if !model.isRestricted { Text("Household").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                TextField("Held At", text: binding.institution, prompt: Text("Bank, broker or exchange"))
                if draft.kind.hasUnits {
                    TextField("Symbol", text: binding.symbol, prompt: Text("Like VT or BTC"))
                }
            }
            Section {
                TextField(draft.editing == nil ? "Worth" : "New Value", text: binding.valueText, prompt: Text("0.00"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                FormError(text: draft.valueError, shown: draft.showErrors)
                DatePicker("On", selection: binding.valueDate, displayedComponents: .date)
                TextField("Note", text: binding.valueNote, prompt: Text("Optional, like “bank statement”"))
                if let asset, !asset.values.isEmpty {
                    ForEach(asset.values.sorted { $0.date > $1.date }) { value in
                        HStack {
                            Text(Formats.date(value.date)).monospacedDigit()
                            if !value.note.isEmpty { Text(value.note).foregroundStyle(.secondary).lineLimit(1) }
                            Spacer()
                            Text(Money.exact(value.value)).monospacedDigit()
                            Button("Delete Value", systemImage: "xmark") { model.delete(value) }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .help("Delete this value")
                        }
                        .font(.callout)
                    }
                }
            } header: {
                Text("What It Is Worth")
            } footer: {
                Text("One value per day: a second one on the same day replaces the first.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if draft.kind.hasUnits {
                Section {
                    ForEach(binding.unitLines) { $line in
                        HStack {
                            DatePicker("Date", selection: $line.date, displayedComponents: .date).labelsHidden()
                            TextField("Units", text: $line.unitsText, prompt: Text("0"))
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                            Button("Remove", systemImage: "minus.circle") {
                                model.assetForm?.unitLines.removeAll { $0.id == line.id }
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                        }
                    }
                    FormError(text: draft.unitsError, shown: draft.showErrors)
                    Button("Add Units", systemImage: "plus") { model.assetForm?.unitLines.append(.init()) }
                        .buttonStyle(.borderless)
                } header: {
                    Text("Units")
                } footer: {
                    Text("Bought, vested or sold (negative). Units dated later, like shares still to vest, don’t count yet.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle("Sold", isOn: binding.isSold)
                if draft.isSold {
                    DatePicker("Sold On", selection: binding.soldOn, displayedComponents: .date)
                }
                TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(2...5)
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let asset { model.delete([asset]) } },
                            cancel: { model.assetForm = nil },
                            save: { model.saveAssetForm() })
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { nameFocused = true }
    }
}
