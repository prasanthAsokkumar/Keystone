import SwiftData
import SwiftUI
import KeystoneKit

/// Agenda: tasks (S-042) and appointments (S-043).
struct AgendaPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tab = model.tab(of: .agenda) ?? .tasks
        Group {
            switch tab {
            case .appointments: AppointmentsTab()
            default: TasksTab()
            }
        }
        .navigationTitle("Agenda")
        .navigationSubtitle(Text(tab.title))
        .toolbar {
            ToolbarItem {
                if tab == .appointments {
                    Button("New Appointment", systemImage: "plus") { model.newAppointment() }
                        .help("Add an appointment")
                } else {
                    Button("New Task", systemImage: "plus") { model.newTask() }
                        .help("Type a new task in the row above the list")
                }
            }
        }
    }
}

/// The quick-add row, the filters and the list. Return in the row adds the task and keeps the cursor there.
private struct TasksTab: View {
    @Environment(AppModel.self) private var model
    @Query private var tasks: [TaskItem]
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var quickFocused: Bool

    var body: some View {
        @Bindable var model = model
        let today = Day.today
        let inView = tasks.filter { model.inView($0.member) }
        let open = inView.filter { !$0.isDone }.count
        let shown = AppModel.ordered(inView.filter(matches))
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.md) {
                quickAdd
                HStack(spacing: Space.sm) {
                    TextField("Search Tasks", text: $model.taskSearch, prompt: Text("Search tasks"))
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: Layout.filterSearchWidth)
                    Picker("Show", selection: $model.taskFilter) {
                        ForEach(TaskFilter.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Spacer()
                    Text("\(open) to do").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
                .gridProbe("filters", area: "tasks")
            }
            .padding(Space.margin)
            .gridArea("tasks")
            Divider()
            if shown.isEmpty {
                ContentUnavailableView {
                    Label(inView.isEmpty ? "No Tasks" : "Nothing Here", systemImage: "checklist")
                } description: {
                    Text(inView.isEmpty ? "Type a task above and press Return." : "No tasks match the search or filter.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(shown) { task in
                        TaskRow(task: task, today: today)
                            // Open tasks due the same day are put in order by dragging one onto another (S-058).
                            .draggable(task.dragKey)
                            .dropDestination(for: String.self) { keys, _ in
                                guard let key = keys.first else { return false }
                                return model.dropTask(key, onto: task, in: shown)
                            }
                    }
                }
                .listStyle(.inset)
                .alternatingRowBackgrounds(.disabled)
            }
        }
        .onChange(of: model.quickTaskFocus, initial: true) { old, new in if new != old { quickFocused = true } }
    }

    private var quickAdd: some View {
        @Bindable var model = model
        return HStack(spacing: Space.sm) {
            TextField("New Task", text: $model.quickTask.title, prompt: Text("Add a task, like Renew passport"))
                .textFieldStyle(.roundedBorder)
                .focused($quickFocused)
                .onSubmit { model.addQuickTask() }
            Picker("Due", selection: $model.quickTask.due) {
                ForEach(QuickTask.Due.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .help("When it’s due")
            if !model.isRestricted {
                Picker("Who Does It", selection: $model.quickTask.member) {
                    Text("Shared").tag(PersistentIdentifier?.none)
                    ForEach(members) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                .labelsHidden()
                .fixedSize()
                .help("Who does it")
            }
            Button("Add Task", systemImage: "plus") { model.addQuickTask() }
                .disabled(model.quickTask.title.trimmingCharacters(in: .whitespaces).isEmpty)
                .help("Add the task (Return)")
        }
        .gridProbe("quick-add", area: "tasks")
    }

    private func matches(_ task: TaskItem) -> Bool {
        switch model.taskFilter {
        case .toDo: if task.isDone { return false }
        case .done: if !task.isDone { return false }
        case .all: break
        }
        let words = model.taskSearch.split(separator: " ")
        return words.allSatisfy { task.title.localizedCaseInsensitiveContains($0) || task.notes.localizedCaseInsensitiveContains($0) }
    }
}

private struct TaskRow: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    let today: Day

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Toggle("Done", isOn: Binding { task.isDone } set: { _ in model.toggle(task) })
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help(task.isDone ? "Mark as not done" : "Mark as done")
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(task.title)
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
                if !task.notes.isEmpty {
                    Text(task.notes).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Chip(text: task.member?.name ?? String(localized: "Shared"), tint: task.member == nil ? nil : Palette.accentText)
            VStack(alignment: .trailing, spacing: Space.xs) {
                dueText
                if task.repeatRule.repeats {
                    Label(task.repeatRule.title, systemImage: "repeat").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: Layout.deadlineColumnWidth, alignment: .trailing)
        }
        .padding(.vertical, Space.xs)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .contentShape(.rect)
        .onTapGesture(count: 2) { model.edit(task) }
        .contextMenu {
            Button("Edit") { model.edit(task) }
            Button(task.isDone ? "Mark as Not Done" : "Mark as Done") { model.toggle(task) }
            Divider()
            Button("Delete", role: .destructive) { model.delete(task) }
        }
        .listRowBackground(model.highlighted == task.persistentModelID ? Palette.accent.opacity(0.12) : nil)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(task) }
    }

    @ViewBuilder
    private var dueText: some View {
        if let done = task.completedOn {
            Text("Done \(Formats.date(done))").font(.callout).foregroundStyle(.secondary)
        } else if let due = task.due {
            if task.state.isOverdue(today: today) {
                Label("Overdue since \(Formats.date(due))", systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(Tone.negative)
            } else {
                Text(due == today ? String(localized: "Due today") : String(localized: "Due \(Formats.date(due))"))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
