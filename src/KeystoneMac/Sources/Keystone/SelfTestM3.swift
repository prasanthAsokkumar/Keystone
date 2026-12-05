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
    }
}
