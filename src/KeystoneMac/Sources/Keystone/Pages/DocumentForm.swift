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
                if let file = draft.file, model.aiReading == file { AIReadingRow() }
                Picker("Type", selection: binding.kind) {
                    ForEach(DocumentKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Member", selection: binding.member) {
                    if !model.isRestricted { Text("Household").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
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
                    Toggle("Pay in Instalments", isOn: binding.inParts)
                    if draft.inParts {
                        Stepper(value: binding.partCount, in: 2...InstalmentPlan.maxParts) {
                            LabeledContent("Parts", value: "\(draft.partCount)")
                        }
                        Picker("Every", selection: binding.everyMonths) {
                            Text("Month").tag(1)
                            Text("2 Months").tag(2)
                            Text("3 Months").tag(3)
                            Text("6 Months").tag(6)
                        }
                    } else {
                        Toggle("Already Paid", isOn: binding.paid)
                        if draft.paid {
                            DatePicker("Paid On", selection: binding.paidDate, displayedComponents: .date)
                        }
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
            if draft.kind.isPayable, !draft.paymentIban.isEmpty {
                Section {
                    LabeledContent("Account") {
                        Text(Iban.formatted(draft.paymentIban)).monospaced().textSelection(.enabled)
                    }
                    if !draft.paymentReference.isEmpty {
                        LabeledContent("Reference") {
                            Text(QrBill.formatted(reference: draft.paymentReference)).monospaced().textSelection(.enabled)
                        }
                    }
                } header: {
                    Label("Pay To (from the QR-Bill)", systemImage: "qrcode")
                }
            }
            if draft.kind.isPayable, draft.inParts {
                Section {
                    ForEach(binding.parts) { $part in
                        let number = (draft.parts.firstIndex { $0.id == part.id } ?? 0) + 1
                        HStack(spacing: Space.sm) {
                            Image(systemName: part.paidOn == nil ? "circle" : "checkmark.circle.fill")
                                .foregroundStyle(part.paidOn == nil ? Color.secondary : Tone.income)
                                .accessibilityLabel(part.paidOn == nil ? "Not paid" : "Paid")
                            DatePicker("Part \(number)", selection: $part.date, displayedComponents: .date)
                            TextField("Amount", text: $part.amountText)
                                .labelsHidden()
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .frame(width: Layout.amountFieldWidth)
                        }
                    }
                    error(draft.partsError, draft)
                } header: {
                    Text("Parts")
                } footer: {
                    Text("Equal parts in whole 5 centimes; the last takes the rest. Each part can be changed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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
        // A new plan re-splits; a part changed by hand stays until the plan changes.
        .onChange(of: PlanKey(draft)) { old, new in
            if new.inParts, old.editing == new.editing { model.documentForm?.splitParts() }
        }
    }

    @ViewBuilder
    private func error(_ text: String?, _ draft: DocumentDraft) -> some View {
        if draft.showErrors, let text {
            Text(text).font(.callout).foregroundStyle(Tone.negative)
        }
    }
}

/// What the parts are split from: changing any of these makes a new split.
private struct PlanKey: Equatable {
    let editing: PersistentIdentifier?
    let inParts: Bool
    let count, every: Int
    let amount: Decimal?
    let first: Date

    init(_ draft: DocumentDraft) {
        editing = draft.editing
        inParts = draft.inParts
        count = draft.partCount
        every = draft.everyMonths
        amount = draft.amount
        first = draft.hasDue ? draft.dueDate : draft.date
    }
}

/// While the local AI reads a paper: the form stays usable, and what it finds fills the fields left as they were.
struct AIReadingRow: View {
    var body: some View {
        LabeledContent {
            ProgressView().controlSize(.small)
        } label: {
            Label("Reading with the local AI…", systemImage: "sparkles")
                .foregroundStyle(.secondary)
        }
    }
}
