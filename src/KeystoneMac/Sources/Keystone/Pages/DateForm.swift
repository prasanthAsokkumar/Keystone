import SwiftData
import SwiftUI
import KeystoneKit

/// Add Date / Edit Date, in the inspector (S-021).
struct DateForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var titleFocused: Bool

    var body: some View {
        if let draft = model.dateForm {
            form(draft)
        }
    }

    private func form(_ draft: DateDraft) -> some View {
        let binding = Binding { model.dateForm ?? draft } set: { model.dateForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Important Date" : "Edit Important Date") {
                Picker("Type", selection: binding.kind) {
                    ForEach(ImportantDateKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                TextField("Title", text: binding.title, prompt: Text(draft.kind.title))
                    .focused($titleFocused)
                Picker("Member", selection: binding.member) {
                    if !model.isRestricted { Text("Household").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                DatePicker(draft.kind == .passport || draft.kind == .idCard || draft.kind == .drivingLicence ? "Valid Until" : "Date",
                           selection: binding.date, displayedComponents: .date)
            }
            Section {
                Picker("Remind Me", selection: binding.leadDays) {
                    ForEach(Array(Set([7, 14, 30, 60, 90, 180, draft.leadDays])).sorted(), id: \.self) { days in
                        Text(Self.leadText(days)).tag(days)
                    }
                }
                Picker("Repeats", selection: binding.repeatMonths) {
                    Text("Never").tag(0)
                    Text("Every 6 Months").tag(6)
                    Text("Every Year").tag(12)
                    Text("Every 2 Years").tag(24)
                    if ![0, 6, 12, 24].contains(draft.repeatMonths) {
                        Text("Every \(draft.repeatMonths) Months").tag(draft.repeatMonths)
                    }
                }
            } header: {
                Text("Reminder")
            } footer: {
                Text(draft.reminderLine).font(.callout.weight(.medium))
            }
            Section("Notes") {
                TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(2...5)
                    .labelsHidden()
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let item = model.importantDate(draft.editing) { model.delete([item]) } },
                            cancel: { model.dateForm = nil },
                            save: { model.saveDateForm() })
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { titleFocused = true }
        .onChange(of: draft.kind) { _, kind in
            guard draft.editing == nil else { return }
            model.dateForm?.leadDays = kind.defaultLeadDays
            model.dateForm?.repeatMonths = kind.defaultRepeatMonths
        }
    }

    static func leadText(_ days: Int) -> String {
        switch days {
        case 7: String(localized: "1 Week Before")
        case 14: String(localized: "2 Weeks Before")
        case 30: String(localized: "1 Month Before")
        case 60: String(localized: "2 Months Before")
        case 90: String(localized: "3 Months Before")
        case 180: String(localized: "6 Months Before")
        default: String(localized: "\(days) Days Before")
        }
    }
}
