import SwiftData
import SwiftUI
import KeystoneKit

/// Edit Task, in the inspector (S-042). New tasks come from the quick-add row.
struct TaskForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]

    var body: some View {
        if let draft = model.taskForm {
            form(draft)
        }
    }

    private func form(_ draft: TaskDraft) -> some View {
        let binding = Binding { model.taskForm ?? draft } set: { model.taskForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Task" : "Edit Task") {
                TextField("What Needs to Be Done", text: binding.title, prompt: Text("Like Renew passport"))
                FormError(text: draft.titleError, shown: draft.showErrors)
                Toggle("Due Date", isOn: binding.hasDue)
                if draft.hasDue {
                    DatePicker("Due On", selection: binding.due, displayedComponents: .date)
                }
                Picker("Who Does It", selection: binding.member) {
                    if !model.isRestricted { Text("Shared").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                TextField("Notes", text: binding.notes, prompt: Text("Details, links, phone numbers"), axis: .vertical)
                    .lineLimit(2...6)
            }
            Section {
                Picker("Repeats", selection: binding.repeatRule) {
                    ForEach(TaskRepeat.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                FormError(text: draft.repeatError, shown: draft.showErrors)
                if draft.editing != nil { Toggle("Done", isOn: binding.isDone) }
            } footer: {
                Text("When you tick a repeating task, the next one is added with its new due date.")
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let task = model.task(draft.editing) { model.delete(task) } },
                            cancel: { model.taskForm = nil },
                            save: { model.saveTaskForm() })
            }
        }
        .formStyle(.grouped)
    }
}
