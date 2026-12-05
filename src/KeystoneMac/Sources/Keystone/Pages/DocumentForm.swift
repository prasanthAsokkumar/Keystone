import SwiftData
import SwiftUI
import KeystoneKit

/// Add Document / Edit Document, in the inspector (S-011).
struct DocumentForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var titleFocused: Bool

    var body: some View {
        if let draft = model.documentForm {
            form(draft)
        }
    }

    private func form(_ draft: DocumentDraft) -> some View {
        let binding = Binding { model.documentForm ?? draft } set: { model.documentForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Document" : "Edit Document") {
                if let file = draft.file {
                    LabeledContent("File") {
                        Label(file.lastPathComponent, systemImage: "doc")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                Picker("Type", selection: binding.kind) {
                    ForEach(DocumentKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Member", selection: binding.member) {
                    Text("Household").tag(PersistentIdentifier?.none)
                    ForEach(members) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                TextField("Title", text: binding.title, prompt: Text(draft.kind.title))
                    .focused($titleFocused)
                error(draft.titleError, draft)
                TextField("From", text: binding.sender, prompt: Text("Company or office"))
                DatePicker("Document Date", selection: binding.date, displayedComponents: .date)
            }
            if draft.kind.isPayable {
                Section("To Pay") {
                    TextField("Amount", text: binding.amountText, prompt: Text("0.00"))
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                    error(draft.amountError, draft)
                    Toggle("Due On", isOn: binding.hasDue)
                    if draft.hasDue {
                        DatePicker("Due Date", selection: binding.dueDate, displayedComponents: .date)
                    }
                    Toggle("Already Paid", isOn: binding.paid)
                    if draft.paid {
                        DatePicker("Paid On", selection: binding.paidDate, displayedComponents: .date)
                    }
                    Toggle(draft.hasDue ? "Add to Expenses on the Due Date" : "Add to Expenses", isOn: binding.addToExpenses)
                        .help("The bill’s amount becomes a one-time expense, so it counts in how long the money lasts.")
                    if draft.addToExpenses {
                        TextField("Category", text: binding.category)
                            .textInputSuggestions {
                                ForEach(Categories.expense, id: \.self) { Text(Categories.display($0)).textInputCompletion($0) }
                            }
                    }
                }
            }
            Section("Notes") {
                TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(3...6)
                    .labelsHidden()
            }
            Section {
                HStack {
                    if draft.editing != nil {
                        Button("Delete", role: .destructive) {
                            if let document = model.document(draft.editing) { model.delete([document]) }
                        }
                    }
                    Spacer()
                    Button("Cancel") { model.documentForm = nil }
                        .keyboardShortcut(.cancelAction)
                    Button(draft.editing == nil ? "Save to Documents" : "Save") { model.saveDocumentForm() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
            } footer: {
                if draft.editing == nil, draft.file != nil {
                    Text("Keystone copies the file into your documents folder as Member/Year/Type/Date Title.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { titleFocused = true }
    }

    @ViewBuilder
    private func error(_ text: String?, _ draft: DocumentDraft) -> some View {
        if draft.showErrors, let text {
            Text(text).font(.callout).foregroundStyle(Tone.negative)
        }
    }
}
