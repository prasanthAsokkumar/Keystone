import SwiftUI
import KeystoneKit

/// Add Household Member / Edit Household Member, in the inspector (S-034).
struct MemberForm: View {
    @Environment(AppModel.self) private var model
    @FocusState private var nameFocused: Bool

    var body: some View {
        if let draft = model.memberForm {
            form(draft)
        }
    }

    private func form(_ draft: MemberDraft) -> some View {
        let binding = Binding { model.memberForm ?? draft } set: { model.memberForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Household Member" : "Edit Household Member") {
                TextField("Name", text: binding.name, prompt: Text("Like Anna Meier"))
                    .focused($nameFocused)
                FormError(text: draft.nameError, shown: draft.showErrors)
                Toggle("Date of Birth", isOn: binding.hasBirthDate)
                if draft.hasBirthDate {
                    DatePicker("Born On", selection: binding.birthDate, in: ...Date.now, displayedComponents: .date)
                }
                TextField("Phone", text: binding.phone, prompt: Text("079 123 45 67"))
                    .textContentType(.telephoneNumber)
                TextField("Email", text: binding.email, prompt: Text("Optional"))
                    .textContentType(.emailAddress)
            }
            Section {
                DisclosureGroup("Health and Emergency", isExpanded: binding.healthOpen) {
                    TextField("Blood Type", text: binding.bloodType, prompt: Text("Like A+"))
                    TextField("Allergies", text: binding.allergies, prompt: Text("Medicines, food, pollen…"), axis: .vertical)
                        .lineLimit(1...4)
                    TextField("Conditions", text: binding.conditions, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...4)
                    TextField("Family Doctor", text: binding.familyDoctor, prompt: Text("Name and phone"))
                    TextField("Emergency Contact", text: binding.emergencyContact, prompt: Text("Name and phone"))
                }
                DisclosureGroup("More Details", isExpanded: binding.moreOpen) {
                    TextField("AHV Number", text: binding.ahvNumber, prompt: Text("756.1234.5678.97"))
                }
            } footer: {
                Text("Kept only on this Mac. “Copy” on Household gives these as text for a doctor or a form.")
            }
            Section {
                FormButtons(isNew: draft.editing == nil, canDelete: !model.isRestricted,
                            delete: { model.memberToDelete = draft.editing },
                            cancel: { model.memberForm = nil },
                            save: { model.saveMemberForm() })
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { if draft.name.isEmpty { nameFocused = true } }
        // Typing in a closed section's field (from editing) opens it, so nothing filled in stays hidden.
        .onChange(of: draft.allergies) { if !draft.allergies.isEmpty { model.memberForm?.healthOpen = true } }
    }
}
