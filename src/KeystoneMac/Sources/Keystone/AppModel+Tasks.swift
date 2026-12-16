import Foundation
import SwiftData
import KeystoneKit

/// What the task form holds while someone types (S-042).
struct TaskDraft: Equatable {
    var editing: PersistentIdentifier?
    var title = ""
    var hasDue = false
    var due = Day.today.date()
    var member: PersistentIdentifier?
    var notes = ""
    var repeatRule = TaskRepeat.never
    var isDone = false
    var showErrors = false

    var titleError: String? {
        title.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Say what needs to be done.") : nil
    }
    var repeatError: String? {
        repeatRule.repeats && !hasDue ? String(localized: "A repeating task needs a due date to count from.") : nil
    }
    var isValid: Bool { titleError == nil && repeatError == nil }

    init() {}

    init(task: TaskItem) {
        editing = task.persistentModelID
        title = task.title
        hasDue = task.due != nil
        due = (task.due ?? .today).date()
        member = task.member?.persistentModelID
        notes = task.notes
        repeatRule = task.repeatRule
        isDone = task.isDone
    }
}

/// The quick-add row above the task list: a title, an optional due date and who does it.
struct QuickTask: Equatable {
    enum Due: String, CaseIterable, Identifiable {
        case none, today, tomorrow, nextWeek, nextMonth
        var id: String { rawValue }

        func day(today: Day) -> Day? {
            switch self {
            case .none: nil
            case .today: today
            case .tomorrow: today.adding(days: 1)
            case .nextWeek: today.adding(days: 7)
            case .nextMonth: today.adding(months: 1)
            }
        }

        var title: String {
            switch self {
            case .none: String(localized: "No Due Date")
            case .today: String(localized: "Today")
            case .tomorrow: String(localized: "Tomorrow")
            case .nextWeek: String(localized: "In a Week")
            case .nextMonth: String(localized: "In a Month")
            }
        }
    }

    var title = ""
    var due = Due.none
    var member: PersistentIdentifier?
}

/// Which tasks the list shows.
enum TaskFilter: String, CaseIterable, Identifiable {
    case toDo, done, all
    var id: String { rawValue }
    var title: String {
        switch self {
        case .toDo: String(localized: "To Do")
        case .done: String(localized: "Done")
        case .all: String(localized: "All")
        }
    }
}

extension AppModel {
    func task(_ id: PersistentIdentifier?) -> TaskItem? { live(id) }

    /// Open tasks first by due date (no date last), done ones newest first.
    nonisolated static func ordered(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.sorted { a, b in
            if a.isDone != b.isDone { return !a.isDone }
            if a.isDone { return (a.completedOn ?? .today) > (b.completedOn ?? .today) }
            switch (a.due, b.due) {
            case let (x?, y?): return x == y ? (a.order, a.createdAt) < (b.order, b.createdAt) : x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return (a.order, a.createdAt) < (b.order, b.createdAt)
            }
        }
    }

    /// File ▸ New ▸ Task: the Tasks tab with the cursor in the quick-add field.
    func newTask() {
        closeForms()
        show(.tasks)
        quickTaskFocus += 1
    }

    /// Adds the quick-add row's task and empties the title for the next one; the due date and member stay.
    @discardableResult
    func addQuickTask(today: Day = .today) -> TaskItem? {
        let title = quickTask.title.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }
        let task = TaskItem(title: title, due: quickTask.due.day(today: today))
        task.member = member(memberSession ?? quickTask.member)
        context.insert(task)
        save()
        quickTask.title = ""
        highlighted = task.persistentModelID
        return task
    }

    func edit(_ task: TaskItem) {
        closeForms()
        taskForm = TaskDraft(task: task)
    }

    @discardableResult
    func saveTaskForm() -> TaskItem? {
        guard var draft = taskForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            taskForm = draft
            return nil
        }
        let task = task(draft.editing) ?? {
            let created = TaskItem(title: "")
            context.insert(created)
            return created
        }()
        task.title = draft.title.trimmingCharacters(in: .whitespaces)
        task.due = draft.hasDue ? Day(draft.due) : nil
        task.member = member(draft.member)
        task.notes = draft.notes
        task.repeatRule = draft.repeatRule
        save()
        taskForm = nil
        // Ticking "Done" in the form works like the checkbox, so a repeating task adds its next one.
        if draft.isDone != task.isDone { toggle(task) }
        highlighted = task.persistentModelID
        return task
    }

    /// Ticks a task and adds the next one of a repeating task, which is returned. Doesn't save.
    @discardableResult
    func finish(_ task: TaskItem, on day: Day) -> TaskItem? {
        task.completedOn = day
        guard task.repeatRule.repeats, let due = task.due else { return nil }
        let next = TaskItem(title: task.title, due: task.repeatRule.next(after: due))
        context.insert(next)
        next.member = task.member
        next.notes = task.notes
        next.repeatRule = task.repeatRule
        return next
    }

    /// Ticks a task done, or open again. A repeating task adds its next one when ticked; Undo takes it away.
    func toggle(_ task: TaskItem, today: Day = .today) {
        let id = task.persistentModelID
        if task.isDone {
            let old = task.completedOn
            task.completedOn = nil
            save()
            registerUndo(String(localized: "Mark Not Done"), notice: String(localized: "“\(task.title)” is open again")) { model in
                model.task(id)?.completedOn = old
                model.save()
                model.notice = nil
            }
            return
        }
        let next = finish(task, on: today)
        save()
        let nextID = next?.persistentModelID
        let text = next?.due.map { String(localized: "Done. Next “\(task.title)” is due \(Formats.date($0)).") }
            ?? String(localized: "Done: “\(task.title)”")
        registerUndo(String(localized: "Mark Done"), notice: text) { model in
            model.task(id)?.completedOn = nil
            if let next = model.task(nextID) { model.context.delete(next) }
            model.save()
            model.notice = nil
        }
    }

    func delete(_ task: TaskItem) {
        if taskForm?.editing == task.persistentModelID { taskForm = nil }
        let c = (task.title, task.notes, task.due, task.member, task.completedOn, task.repeatRule, task.createdAt)
        context.delete(task)
        save()
        registerUndo(String(localized: "Delete Task"), notice: String(localized: "Deleted “\(c.0)”")) { model in
            let t = TaskItem(title: c.0, due: c.2)
            t.notes = c.1; t.member = c.3; t.completedOn = c.4; t.repeatRule = c.5; t.createdAt = c.6
            model.context.insert(t)
            model.save()
            model.notice = nil
        }
    }
}

extension TaskRepeat {
    var title: String {
        switch self {
        case .never: String(localized: "Never")
        case .weekly: String(localized: "Every Week")
        case .monthly: String(localized: "Every Month")
        case .quarterly: String(localized: "Every Quarter")
        case .yearly: String(localized: "Every Year")
        }
    }
}
