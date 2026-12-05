import SwiftData
import SwiftUI
import KeystoneKit

/// Add Savings Goal / Edit Savings Goal, in the inspector (S-030).
struct GoalForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Account.order) private var accounts: [Account]
    @FocusState private var nameFocused: Bool

    var body: some View {
        if let draft = model.goalForm {
            form(draft)
        }
    }

    private func form(_ draft: GoalDraft) -> some View {
        let binding = Binding { model.goalForm ?? draft } set: { model.goalForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Savings Goal" : "Edit Savings Goal") {
                TextField("Name", text: binding.name, prompt: Text("Holiday, new car, emergency fund…"))
                    .focused($nameFocused)
                FormError(text: draft.nameError, shown: draft.showErrors)
                TextField("Amount", text: binding.targetText, prompt: Text("0.00"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                FormError(text: draft.targetError, shown: draft.showErrors)
                Toggle("Save by a Date", isOn: binding.hasDate)
                if draft.hasDate {
                    DatePicker("By", selection: binding.targetDate, displayedComponents: .date)
                }
            }
            Section {
                Picker("Kept In", selection: binding.account) {
                    Text("Tracked by Hand").tag(PersistentIdentifier?.none)
                    ForEach(accounts) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                if draft.account == nil {
                    TextField("Saved So Far", text: binding.savedText, prompt: Text("0.00"))
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                    FormError(text: draft.savedError, shown: draft.showErrors)
                }
            } header: {
                Text("Progress")
            } footer: {
                Text(draft.account == nil ? "Update what you've saved by hand." : "The account's balance is what you've saved.")
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let goal = model.goal(draft.editing) { model.delete([goal]) } },
                            cancel: { model.goalForm = nil },
                            save: { model.saveGoalForm() })
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { if draft.name.isEmpty { nameFocused = true } }
    }
}
