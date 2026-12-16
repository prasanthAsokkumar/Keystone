import SwiftData
import SwiftUI
import KeystoneKit

/// Add Contract / Edit Contract, in the inspector (S-020).
struct ContractForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var providerFocused: Bool

    var body: some View {
        if let draft = model.contractForm {
            form(draft)
        }
    }

    private func form(_ draft: ContractDraft) -> some View {
        let binding = Binding { model.contractForm ?? draft } set: { model.contractForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Contract" : "Edit Contract") {
                TextField("With", text: binding.provider, prompt: Text("Swisscom, landlord, gym…"))
                    .focused($providerFocused)
                FormError(text: draft.providerError, shown: draft.showErrors)
                Picker("Type", selection: binding.kind) {
                    ForEach(ContractKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Member", selection: binding.member) {
                    if !model.isRestricted { Text("Household").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
            }
            Section("Cost") {
                TextField("Cost", text: binding.costText, prompt: Text("0.00"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                FormError(text: draft.costError, shown: draft.showErrors)
                Picker("Paid", selection: binding.costRecurrence) {
                    ForEach([Recurrence.monthly, .quarterly, .yearly], id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Add the Cost to Expenses", isOn: binding.addCost)
                if draft.addCost {
                    DatePicker("First Payment", selection: binding.costStart, displayedComponents: .date)
                }
            }
            Section {
                Toggle("Current Term Ends On", isOn: binding.hasTermEnd)
                if draft.hasTermEnd {
                    DatePicker("Term Ends", selection: binding.termEnd, displayedComponents: .date)
                }
                Stepper(value: binding.noticeMonths, in: 0...12) {
                    LabeledContent("Notice Period", value: String(localized: "\(draft.noticeMonths) months"))
                }
                if draft.hasTermEnd {
                    Toggle("Renews by Itself", isOn: binding.renews)
                }
            } header: {
                Text("Cancelling")
            } footer: {
                VStack(alignment: .leading, spacing: Space.xs) {
                    if let line = draft.cancelByLine {
                        Text(line).font(.callout.weight(.medium)).foregroundStyle(.primary)
                    }
                    GuideNote("Rent can usually only end on the official moving dates of your canton. A guide, not advice.")
                }
            }
            Section {
                DisclosureGroup("More Details", isExpanded: binding.moreOpen) {
                    TextField("Customer Number", text: binding.customerNumber)
                    TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            Section {
                FormButtons(isNew: draft.editing == nil, addTitle: "Add",
                            delete: { if let contract = model.contract(draft.editing) { model.delete([contract]) } },
                            cancel: { model.contractForm = nil },
                            save: { model.saveContractForm() })
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { providerFocused = true }
        .onChange(of: draft.kind) { _, kind in
            guard draft.editing == nil else { return }
            model.contractForm?.noticeMonths = kind.defaultNoticeMonths
        }
    }
}

/// A form field's error, shown once Save was tried.
struct FormError: View {
    let text: String?
    let shown: Bool

    var body: some View {
        if shown, let text {
            Text(text).font(.callout).foregroundStyle(Tone.negative)
        }
    }
}

/// Delete (when editing), Cancel and Add/Save at the bottom of an inspector form.
struct FormButtons: View {
    let isNew: Bool
    var addTitle: LocalizedStringKey = "Add"
    var canDelete = true
    let delete: () -> Void
    let cancel: () -> Void
    let save: () -> Void

    var body: some View {
        HStack {
            if !isNew, canDelete {
                Button("Delete", role: .destructive, action: delete)
            }
            Spacer()
            Button("Cancel", action: cancel)
                .keyboardShortcut(.cancelAction)
            Button(isNew ? addTitle : "Save", action: save)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
        }
    }
}
