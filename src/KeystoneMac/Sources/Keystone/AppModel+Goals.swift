import Foundation
import SwiftData
import KeystoneKit

/// What the savings goal form holds while someone types (S-030).
struct GoalDraft: Equatable {
    var editing: PersistentIdentifier?
    var name = ""
    var targetText = ""
    var hasDate = false
    var targetDate = Day.today.adding(years: 1).date()
    /// nil: tracked by hand.
    var account: PersistentIdentifier?
    var savedText = ""
    var showErrors = false

    var target: Decimal? { Money.parse(targetText) }
    var saved: Decimal? { savedText.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : Money.parse(savedText) }

    var nameError: String? {
        name.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter what you're saving for.") : nil
    }
    var targetError: String? {
        (target ?? 0) > 0 ? nil : String(localized: "Enter the amount you want to save.")
    }
    var savedError: String? {
        account != nil || (saved ?? -1) >= 0 ? nil : String(localized: "Enter what you've saved so far, or leave it empty.")
    }
    var isValid: Bool { nameError == nil && targetError == nil && savedError == nil }

    init(name: String = "", target: Decimal? = nil) {
        self.name = name
        targetText = target.map { Money.number($0, cents: false) } ?? ""
    }

    init(goal: SavingsGoal) {
        editing = goal.persistentModelID
        name = goal.name
        targetText = Money.number(goal.target, cents: Money.hasCents(goal.target))
        hasDate = goal.targetDate != nil
        targetDate = (goal.targetDate ?? Day.today.adding(years: 1)).date()
        account = goal.account?.persistentModelID
        savedText = goal.saved == 0 ? "" : Money.number(goal.saved, cents: Money.hasCents(goal.saved))
    }
}

extension AppModel {
    var goals: [SavingsGoal] { fetch(SavingsGoal.self).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }

    func goal(_ id: PersistentIdentifier?) -> SavingsGoal? { id.flatMap { context.model(for: $0) as? SavingsGoal } }

    /// The goal's account balance today, or what was saved by hand.
    func saved(for goal: SavingsGoal, ledger: Ledger? = nil) -> Decimal {
        guard let account = goal.account else { return goal.saved }
        return (ledger ?? self.ledger()).balance(of: account)
    }

    func progress(of goal: SavingsGoal, ledger: Ledger? = nil, today: Day = .today) -> GoalProgress {
        GoalProgress(target: goal.target, saved: saved(for: goal, ledger: ledger), targetDate: goal.targetDate, today: today)
    }

    func newGoal() {
        closeForms()
        goalForm = GoalDraft()
        sidebar = .planning
    }

    /// A goal of three months' living costs, already filled in.
    func newEmergencyFund() {
        closeForms()
        let living = ledger().summary.livingCostsPerMonth
        var draft = GoalDraft(name: String(localized: "Emergency Fund"), target: GoalProgress.emergencyFund(livingCostsPerMonth: living))
        draft.account = accounts.first { $0.kind == .savings }?.persistentModelID
        goalForm = draft
        sidebar = .planning
    }

    func edit(_ goal: SavingsGoal) {
        closeForms()
        goalForm = GoalDraft(goal: goal)
    }

    @discardableResult
    func saveGoalForm() -> SavingsGoal? {
        guard var draft = goalForm else { return nil }
        guard draft.isValid, let target = draft.target else {
            draft.showErrors = true
            goalForm = draft
            return nil
        }
        let goal = goal(draft.editing) ?? {
            let created = SavingsGoal(name: "", target: 0)
            created.order = (goals.map(\.order).max() ?? -1) + 1
            context.insert(created)
            return created
        }()
        goal.name = draft.name.trimmingCharacters(in: .whitespaces)
        goal.target = target
        goal.targetDate = draft.hasDate ? Day(draft.targetDate) : nil
        goal.account = account(draft.account)
        goal.saved = goal.account == nil ? (draft.saved ?? 0) : 0
        // A planned transfer follows the goal's date; one into an account the goal no longer uses is dropped from the goal.
        if let transfer = goal.transfer {
            if transfer.toAccount?.persistentModelID != goal.account?.persistentModelID { goal.transfer = nil }
            else { transfer.endDate = goal.targetDate }
        }
        save()
        sidebar = .planning
        highlighted = goal.persistentModelID
        goalForm = nil
        return goal
    }

    /// Whether "Save Monthly" can add a transfer: an account other than the main one, a monthly figure, none added yet.
    func canPlanTransfer(for goal: SavingsGoal, progress: GoalProgress) -> Bool {
        guard goal.transfer == nil, let to = goal.account, let main = accounts.first, main.persistentModelID != to.persistentModelID else { return false }
        return (progress.monthlyNeeded ?? 0) > 0
    }

    /// Adds a monthly transfer from the main account into the goal's account until its date, so the runway counts it.
    @discardableResult
    func planTransfer(for goal: SavingsGoal) -> Entry? {
        let progress = progress(of: goal)
        guard canPlanTransfer(for: goal, progress: progress), let monthly = progress.monthlyNeeded,
              let from = accounts.first, let to = goal.account else { return nil }
        let entry = Entry(summary: String(localized: "Saving for \(goal.name)"), amount: monthly, kind: .transfer,
                          recurrence: .monthly, date: Day.today.monthStart.adding(months: 1), endDate: goal.targetDate,
                          account: from, toAccount: to)
        context.insert(entry)
        goal.transfer = entry
        save()
        let goalID = goal.persistentModelID
        registerUndo(String(localized: "Add Transfer"),
                     notice: String(localized: "\(Money.text(monthly)) a month from \(from.name) to \(to.name), from \(Formats.date(entry.date))")) { model in
            if let goal = model.goal(goalID), let transfer = goal.transfer {
                goal.transfer = nil
                model.context.delete(transfer)
                model.save()
            }
            model.notice = nil
        }
        return entry
    }

    /// Deletes goals; a planned transfer stays, it's money already planned. Undo brings them back.
    func delete(_ goals: [SavingsGoal]) {
        guard !goals.isEmpty else { return }
        let copies = goals.map { ($0.name, $0.target, $0.targetDate, $0.account, $0.saved, $0.transfer, $0.order, $0.createdAt) }
        if let editing = goalForm?.editing, goals.contains(where: { $0.persistentModelID == editing }) { goalForm = nil }
        let text = goals.count == 1 ? String(localized: "Deleted “\(goals[0].name)”") : String(localized: "Deleted \(goals.count) goals")
        goals.forEach(context.delete)
        save()
        registerUndo(String(localized: "Delete Goal"), notice: text) { model in
            for c in copies {
                let goal = SavingsGoal(name: c.0, target: c.1)
                goal.targetDate = c.2; goal.account = c.3; goal.saved = c.4; goal.transfer = c.5; goal.order = c.6; goal.createdAt = c.7
                model.context.insert(goal)
            }
            model.save()
            model.notice = nil
        }
    }
}
