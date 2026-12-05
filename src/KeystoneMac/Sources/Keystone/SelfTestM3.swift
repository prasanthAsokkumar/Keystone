import AppKit
import Foundation
import SwiftData
import KeystoneKit

/// M3's checks, one block per story, after M2's.
extension SelfTest {
    static func runM3(_ model: AppModel) async {
        // S-041 Change or skip one time
        let start = Day.today.monthStart.adding(months: -2)
        let rent = Entry(summary: "Selftest rent", amount: 1000, kind: .expense, recurrence: .monthly, date: start)
        model.context.insert(rent)
        model.save()
        func total() -> Decimal {
            let ledger = Ledger(accounts: model.accounts, entries: [rent])
            return Schedule.expand(ledger.records, from: start, to: start.adding(months: 5)).reduce(0) { $0 + $1.amount }
        }
        check("S-041 six regular times before any change", total() == 6000)
        model.changeOneTime(rent)
        let next = model.entryForm?.changeDate
        check("S-041 Change One Time opens on the next time from today", next.map { $0 >= .today } == true && model.entryForm?.changesOpen == true)
        model.entryForm?.changeAmountText = "1500"
        model.entryForm?.applyChange()
        model.entryForm?.changeDate = start
        model.entryForm?.changeSkips = true
        model.entryForm?.applyChange()
        model.saveEntryForm()
        check("S-041 a changed amount counts and a skipped time is left out", rent.changes.count == 2 && total() == 5500)
        model.edit(rent)
        model.entryForm?.date = start.adding(days: 1).date()
        model.saveEntryForm()
        check("S-041 changes on dates the entry no longer has are dropped", rent.changes.isEmpty)
        model.context.delete(rent)
        model.save()
        model.selection = []

        // S-042 Tasks
        model.newTask()
        check("S-042 New Task opens Agenda ▸ Tasks", model.sidebar == .agenda && model.tab(of: .agenda) == .tasks)
        model.quickTask = QuickTask(title: "Selftest bins", due: .tomorrow, member: nil)
        let bins = model.addQuickTask()
        check("S-042 Return adds the quick-add task and empties the title",
              bins?.due == Day.today.adding(days: 1) && model.quickTask.title.isEmpty && model.quickTask.due == .tomorrow)
        if let bins {
            model.edit(bins)
            model.taskForm?.repeatRule = .weekly
            model.saveTaskForm()
            model.toggle(bins)
            let nextBins = model.fetch(TaskItem.self).filter { $0.title == "Selftest bins" && !$0.isDone }
            check("S-042 ticking a weekly task adds the next one a week after its due date",
                  bins.isDone && nextBins.count == 1 && nextBins.first?.due == Day.today.adding(days: 8))
            model.undoManager?.undo()
            check("S-042 Undo opens it again and takes the next one away",
                  !bins.isDone && model.fetch(TaskItem.self).filter { $0.title == "Selftest bins" }.count == 1)
            model.undoManager?.removeAllActions()
            model.delete(bins)
        }
        model.quickTask = QuickTask()
        model.notice = nil
    }
}
