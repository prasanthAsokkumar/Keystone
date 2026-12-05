import SwiftData
import SwiftUI
import KeystoneKit

/// Add Entry / Edit Entry, in the inspector beside the page (S-002, S-003, S-004, S-006).
struct EntryForm: View {
    @Environment(AppModel.self) private var model
    @Query private var accounts: [Account]
    @Query(sort: \Member.createdAt) private var members: [Member]
    @Query private var entries: [Entry]
    @FocusState private var focus: Field?

    private enum Field { case summary, amount }

    private var orderedAccounts: [Account] { accounts.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }

    var body: some View {
        if let draft = model.entryForm {
            form(draft)
        } else {
            ContentUnavailableView("No Entry", systemImage: "square.and.pencil")
        }
    }

    private func form(_ draft: EntryDraft) -> some View {
        let binding = Binding { model.entryForm ?? draft } set: { model.entryForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Entry" : "Edit Entry") {
                Picker("Type", selection: binding.kind) {
                    ForEach(EntryKind.allCases.filter { $0 != .transfer || accounts.count > 1 }, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Entry type")

                if draft.kind == .transfer {
                    accountPicker("From", binding.account)
                    accountPicker("To", binding.toAccount)
                    error(draft.accountsError, draft)
                    TextField("Description", text: binding.summary, prompt: Text("Transfer"))
                } else {
                    if accounts.count > 1 { accountPicker("Account", binding.account) }
                    TextField("Description", text: binding.summary)
                        .focused($focus, equals: .summary)
                    error(draft.summaryError, draft)
                }
                TextField("Amount", text: binding.amountText, prompt: Text("0.00"))
                    .focused($focus, equals: .amount)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                error(draft.amountError, draft)
                if draft.kind != .transfer {
                    Picker("Member", selection: binding.member) {
                        Text("Shared").tag(PersistentIdentifier?.none)
                        ForEach(members) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                    }
                    TextField("Category", text: binding.category)
                        .textInputSuggestions {
                            ForEach(suggestions(draft), id: \.self) { Text(Categories.display($0)).textInputCompletion($0) }
                        }
                }
            }
            Section {
                Picker("How Often", selection: binding.recurrence) {
                    ForEach(Recurrence.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                DatePicker(draft.recurrence.isRecurring ? "Starts On" : "Date", selection: binding.date, displayedComponents: .date)
                if draft.recurrence.isRecurring {
                    Toggle("Ends On (optional)", isOn: binding.hasEnd)
                    if draft.hasEnd {
                        DatePicker("Ends On", selection: binding.endDate, displayedComponents: .date)
                        error(draft.endError, draft)
                    }
                    if let line = draft.scheduleLine {
                        Text(line).font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                HStack {
                    if draft.editing != nil {
                        Button("Delete", role: .destructive) {
                            if let id = draft.editing, let entry = model.entry(id) { model.delete([entry]) }
                        }
                    }
                    Spacer()
                    Button("Cancel") { model.entryForm = nil }
                        .keyboardShortcut(.cancelAction)
                    Button(draft.editing == nil ? "Add" : "Save") {
                        if model.saveEntryForm() != nil, model.entryForm != nil { focus = draft.kind == .transfer ? .amount : .summary }
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                }
            } footer: {
                if draft.editing == nil {
                    Text("The form stays open, so you can add several in a row.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { focus = draft.kind == .transfer ? .amount : .summary }
    }

    private func accountPicker(_ title: LocalizedStringKey, _ selection: Binding<PersistentIdentifier?>) -> some View {
        Picker(title, selection: selection) {
            ForEach(orderedAccounts) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
        }
    }

    @ViewBuilder
    private func error(_ text: String?, _ draft: EntryDraft) -> some View {
        if draft.showErrors, let text {
            Text(text).font(.callout).foregroundStyle(Tone.negative)
        }
    }

    /// Built-in categories and the household's own, matching what is typed.
    private func suggestions(_ draft: EntryDraft) -> [String] {
        let used = entries.filter { $0.kind == draft.kind }.map(\.category)
        let all = Categories.suggestions(for: draft.kind, used: used)
        let typed = draft.category.trimmingCharacters(in: .whitespaces)
        return typed.isEmpty ? all : all.filter { $0.localizedCaseInsensitiveContains(typed) && $0 != typed }
    }
}
