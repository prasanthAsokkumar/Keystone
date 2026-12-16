import SwiftData
import SwiftUI
import KeystoneKit

/// Add / Edit Pension Account, with its yearly statements (S-027).
struct PensionForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var nameFocused: Bool

    var body: some View {
        if let draft = model.pensionForm {
            form(draft)
        }
    }

    private func form(_ draft: PensionDraft) -> some View {
        let binding = Binding { model.pensionForm ?? draft } set: { model.pensionForm = $0 }
        let account = model.pensionAccount(draft.editing)
        return Form {
            Section(draft.editing == nil ? "Add Pension Account" : "Edit Pension Account") {
                TextField("Name", text: binding.name, prompt: Text("Provider, like “VIAC 3a”"))
                    .focused($nameFocused)
                FormError(text: draft.nameError, shown: draft.showErrors)
                Picker("Type", selection: binding.pillar) {
                    ForEach(PensionPillar.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Member", selection: binding.member) {
                    if !model.isRestricted { Text("Household").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
            }
            if let account {
                Section {
                    ForEach(account.statements.sorted { $0.date > $1.date }) { statement in
                        HStack {
                            Text(Formats.date(statement.date)).monospacedDigit()
                            Spacer()
                            Text(account.pillar.hasSavings ? Money.exact(statement.balance)
                                 : statement.projectedPension.map { String(localized: "\(Money.text($0)) a year") } ?? "")
                                .monospacedDigit()
                        }
                        .contentShape(.rect)
                        .onTapGesture { model.edit(statement) }
                        .contextMenu {
                            Button("Edit") { model.edit(statement) }
                            Button("Delete", role: .destructive) { model.delete(statement) }
                        }
                    }
                    Button("Add Statement…", systemImage: "plus") { model.newStatement(for: account) }
                        .buttonStyle(.borderless)
                } header: {
                    Text("Yearly Statements")
                } footer: {
                    Text("Enter what each year’s letter says. Click one to change it.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let account { model.delete([account]) } },
                            cancel: { model.pensionForm = nil },
                            save: { model.savePensionForm() })
            } footer: {
                if draft.editing == nil {
                    Text("Add the yearly statements once the account is saved.").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { nameFocused = draft.editing == nil }
    }
}

/// Add / Edit Statement: what one yearly letter says (S-027).
struct StatementForm: View {
    @Environment(AppModel.self) private var model
    @Query private var documents: [Document]

    var body: some View {
        if let draft = model.statementForm {
            form(draft)
        }
    }

    private func form(_ draft: StatementDraft) -> some View {
        let binding = Binding { model.statementForm ?? draft } set: { model.statementForm = $0 }
        let account = model.pensionAccount(draft.account)
        let letters = documents.filter { model.mayRead($0.member) && ([.statement, .letter, .other].contains($0.kind) || $0.persistentModelID == draft.document) }
            .sorted { $0.date > $1.date }
        return Form {
            Section {
                DatePicker("Valid On", selection: binding.date, displayedComponents: .date)
                if draft.pillar.hasSavings {
                    amount(draft.pillar == .pensionFund ? "Retirement Savings" : "Balance", binding.balanceText)
                    FormError(text: draft.balanceError, shown: draft.showErrors)
                    amount("Paid In This Year", binding.paidInText)
                }
                if draft.pillar == .pensionFund {
                    amount("Projected Savings at 65", binding.capitalText)
                    amount("Projected Pension a Year", binding.pensionText)
                    amount("Buy-In Possible", binding.buyInText)
                } else if draft.pillar == .ahv {
                    amount("Projected Pension a Year", binding.pensionText)
                }
                FormError(text: draft.numbersError, shown: draft.showErrors)
            } header: {
                Text(draft.editing == nil ? "Add Statement" : "Edit Statement")
                if let account { Text(account.name).font(.callout).foregroundStyle(.secondary) }
            }
            Section("Letter") {
                Picker("Document", selection: binding.document) {
                    Text("None").tag(PersistentIdentifier?.none)
                    ForEach(letters) { Text("\($0.title) · \(Formats.date($0.date))").tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                // The local AI reads the figures from the chosen letter (S-060).
                if model.ai != nil, let letter = draft.document.flatMap(model.document), model.mayRead(letter.member), model.filer.exists(letter.path) {
                    let file = model.filer.url(letter.path)
                    if model.aiReading == file {
                        AIReadingRow()
                    } else {
                        LabeledContent("Local AI") {
                            Button("Read the Figures") { model.readPensionLetter(file) }
                                .help("Fill in this statement from the letter, read on this Mac")
                        }
                    }
                }
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let statement = model.statement(draft.editing) { model.delete(statement) } },
                            cancel: { model.statementForm = nil },
                            save: { model.saveStatementForm() })
            }
        }
        .formStyle(.grouped)
    }

    private func amount(_ title: LocalizedStringKey, _ text: Binding<String>) -> some View {
        TextField(title, text: text, prompt: Text("0.00"))
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
    }
}
