import SwiftData
import SwiftUI
import KeystoneKit

/// Add Debt / Edit Debt, in the inspector (S-023).
struct DebtForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @Query(sort: \Account.order) private var accounts: [Account]
    @FocusState private var nameFocused: Bool

    var body: some View {
        if let draft = model.debtForm {
            form(draft)
        }
    }

    private func form(_ draft: DebtDraft) -> some View {
        let binding = Binding { model.debtForm ?? draft } set: { model.debtForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Debt" : "Edit Debt") {
                TextField("Name", text: binding.name, prompt: Text("Car loan, family loan…"))
                    .focused($nameFocused)
                FormError(text: draft.nameError, shown: draft.showErrors)
                TextField("Still Owed", text: binding.balanceText, prompt: Text("0.00"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                FormError(text: draft.balanceError, shown: draft.showErrors)
                DatePicker("Owed On", selection: binding.start, displayedComponents: .date)
                    .help("The day this amount was owed. Only payments after it are planned.")
            }
            Section("Repayment") {
                Picker("Repaid", selection: binding.repayment) {
                    ForEach(DebtRepayment.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                TextField("Interest a Year (%)", text: binding.rateText, prompt: Text("0"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                FormError(text: draft.rateError, shown: draft.showErrors)
                if draft.repayment != .allAtOnce {
                    TextField(draft.repayment == .interestOnly ? "Repaid a Month (Besides Interest)" : "Monthly Payment",
                              text: binding.paymentText, prompt: Text("0.00"))
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                    FormError(text: draft.paymentError, shown: draft.showErrors)
                }
                DatePicker(draft.repayment == .allAtOnce ? "Due On" : "First Payment On",
                           selection: binding.firstPayment, displayedComponents: .date)
                if accounts.count > 1, !model.isRestricted {
                    Picker("Paid From", selection: binding.account) {
                        ForEach(accounts) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                    }
                }
                Picker("Member", selection: binding.member) {
                    if !model.isRestricted { Text("Household").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
            }
            if let line = draft.planLine {
                Section {
                    Label(line, systemImage: "calendar.badge.checkmark").font(.callout.weight(.medium))
                } footer: {
                    Text("Payments count in how long the money lasts.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Notes") {
                TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(2...5)
                    .labelsHidden()
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let debt = model.debt(draft.editing) { model.delete([debt]) } },
                            cancel: { model.debtForm = nil },
                            save: { model.saveDebtForm() })
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) {
            nameFocused = true
            if draft.account == nil { model.debtForm?.account = accounts.first?.persistentModelID }
        }
    }
}
