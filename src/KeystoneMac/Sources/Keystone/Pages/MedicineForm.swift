import SwiftData
import SwiftUI
import KeystoneKit

/// Add Medicine / Edit Medicine, in the inspector (S-035).
struct MedicineForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var nameFocused: Bool

    var body: some View {
        if let draft = model.medicineForm {
            form(draft)
        }
    }

    private func form(_ draft: MedicineDraft) -> some View {
        let binding = Binding { model.medicineForm ?? draft } set: { model.medicineForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Medicine" : "Edit Medicine") {
                TextField("Medicine", text: binding.name, prompt: Text("Like Ibuprofen"))
                    .focused($nameFocused)
                FormError(text: draft.nameError, shown: draft.showErrors)
                TextField("Strength", text: binding.strength, prompt: Text("Like 400 mg"))
                Picker("Member", selection: binding.member) {
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                TextField("For", text: binding.reason, prompt: Text("Like thyroid"))
            }
            Section("How It’s Taken") {
                LabeledContent("Each Time") {
                    HStack(spacing: Space.sm) {
                        TextField("Each Time", value: binding.dose, format: .number.precision(.fractionLength(0...2)))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: Layout.amountFieldWidth)
                        Stepper("Each Time", value: binding.dose, in: 0.25...20, step: 0.5)
                            .labelsHidden()
                        TextField("Unit", text: binding.unit, prompt: Text("tablet"))
                            .labelsHidden()
                    }
                }
                Toggle("Only When Needed", isOn: binding.asNeeded)
                if !draft.asNeeded {
                    Toggle("Morning", isOn: binding.morning)
                    Toggle("Noon", isOn: binding.noon)
                    Toggle("Evening", isOn: binding.evening)
                    Toggle("Night", isOn: binding.night)
                }
                FormError(text: draft.timesError, shown: draft.showErrors)
            }
            Section {
                DisclosureGroup("Supply, Prescription and Dates", isExpanded: binding.supplyOpen) {
                    TextField("On Hand", text: binding.stockText, prompt: Text("Like 28"))
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                    if draft.stock != nil {
                        DatePicker("Counted On", selection: binding.countedOn, in: ...Date.now, displayedComponents: .date)
                    }
                    TextField("Pack Size", text: binding.packText, prompt: Text("For one-click refill"))
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                    Toggle("Prescription Valid Until", isOn: binding.hasPrescription)
                    if draft.hasPrescription {
                        DatePicker("Until", selection: binding.prescriptionUntil, displayedComponents: .date)
                    }
                    TextField("Prescribed By", text: binding.prescribedBy, prompt: Text("Optional"))
                    Toggle("Course Ends", isOn: binding.hasEnd)
                    if draft.hasEnd {
                        DatePicker("Last Day", selection: binding.endsOn, displayedComponents: .date)
                    }
                    TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...4)
                }
            } footer: {
                if let line = draft.supplyLine { Text(line).font(.callout.weight(.medium)) }
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let medicine = model.medicine(draft.editing) { model.delete(medicine) } },
                            cancel: { model.medicineForm = nil },
                            save: { model.saveMedicineForm() })
            } footer: {
                Text("Amounts are what you enter. Follow your doctor and the package leaflet.")
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { if draft.name.isEmpty { nameFocused = true } }
    }
}
