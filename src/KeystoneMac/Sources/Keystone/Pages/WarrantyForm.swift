import SwiftData
import SwiftUI
import KeystoneKit

/// Add Warranty / Edit Warranty, in the inspector (S-022).
struct WarrantyForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    // Not sorted by the query: `Day` is stored as a composite, which a fetch can't sort by.
    @Query private var documents: [Document]
    @FocusState private var itemFocused: Bool

    var body: some View {
        if let draft = model.warrantyForm {
            form(draft)
        }
    }

    /// Receipts are bills, invoices and other papers; the linked one always shows.
    private func receipts(_ draft: WarrantyDraft) -> [Document] {
        documents.filter { model.mayRead($0.member) && ([.bill, .invoice, .other].contains($0.kind) || $0.persistentModelID == draft.receipt) }
            .sorted { $0.date > $1.date }
    }

    private func form(_ draft: WarrantyDraft) -> some View {
        let binding = Binding { model.warrantyForm ?? draft } set: { model.warrantyForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Warranty" : "Edit Warranty") {
                TextField("Item", text: binding.item, prompt: Text("Washing machine, laptop…"))
                    .focused($itemFocused)
                FormError(text: draft.itemError, shown: draft.showErrors)
                TextField("Bought At", text: binding.store, prompt: Text("Shop"))
                DatePicker("Bought On", selection: binding.purchased, displayedComponents: .date)
                TextField("Price", text: binding.priceText, prompt: Text("0.00"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                FormError(text: draft.priceError, shown: draft.showErrors)
                Picker("Member", selection: binding.member) {
                    if !model.isRestricted { Text("Household").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
            }
            Section {
                Picker("Warranty", selection: binding.months) {
                    ForEach(Array(Set([12, 24, 36, 60, draft.months])).sorted(), id: \.self) { months in
                        Text(months % 12 == 0 ? String(localized: "\(months / 12) Years") : String(localized: "\(months) Months")).tag(months)
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("Covered until \(Formats.date(draft.until))").font(.callout.weight(.medium))
                    GuideNote("2 years by law in Switzerland unless the shop says otherwise. A guide, not advice.")
                }
            }
            Section("Receipt") {
                Picker("Receipt", selection: binding.receipt) {
                    Text("None").tag(PersistentIdentifier?.none)
                    ForEach(receipts(draft)) { document in
                        Text("\(document.title) · \(Formats.date(document.date))").tag(PersistentIdentifier?.some(document.persistentModelID))
                    }
                }
                if let receipt = model.document(draft.receipt), model.mayRead(receipt.member) {
                    Button("Open Receipt") { model.open(receipt) }
                        .disabled(!model.filer.exists(receipt.path))
                }
            }
            Section("Notes") {
                TextField("Notes", text: binding.notes, prompt: Text("Serial number, how to claim…"), axis: .vertical)
                    .lineLimit(2...5)
                    .labelsHidden()
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let w = model.warranty(draft.editing) { model.delete([w]) } },
                            cancel: { model.warrantyForm = nil },
                            save: { model.saveWarrantyForm() })
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { itemFocused = true }
    }
}
