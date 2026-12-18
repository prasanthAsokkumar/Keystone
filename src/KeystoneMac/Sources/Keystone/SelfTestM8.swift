import Foundation
import SwiftData
import KeystoneKit

/// M8's checks: the big bills reserve (S-079).
extension SelfTest {
    static func runM8(_ model: AppModel) async {
        reserve(model, today: .today)
        model.notice = nil
        model.undoManager?.removeAllActions()
        model.save()
    }

    private static func reserve(_ model: AppModel, today: Day) {
        let savedAccount = model.settings.reserveAccount, savedTransfer = model.settings.reserveTransfer
        model.settings.reserveAccount = ""
        model.settings.reserveTransfer = ""
        let before = model.billReserve().plan
        let yearly = Entry(summary: "Selftest yearly", amount: 1_200, kind: .expense, recurrence: .yearly, date: today.adding(months: -2))
        let monthly = Entry(summary: "Selftest monthly", amount: 500, kind: .expense, recurrence: .monthly, date: today.adding(months: -2))
        let pot = Account(name: "Selftest pot", kind: .savings, order: 98)
        let bill = Document(title: "Selftest open bill", kind: .bill, date: today)
        bill.amount = 600
        bill.dueDate = today.adding(days: 20)
        model.context.insert(yearly)
        model.context.insert(monthly)
        model.context.insert(pot)
        model.context.insert(bill)
        model.save()
        let plan = model.billReserve().plan
        check("S-079 yearly expenses and open bills count, monthly ones don't", plan.total == before.total + 1_800
              && plan.bills.contains { $0.name == "Selftest yearly" && $0.date == today.adding(months: 10) })
        model.markPaid([bill])
        check("S-079 a paid bill is no longer reserved for", model.billReserve().plan.total == before.total + 1_200)

        model.planReserve(into: pot)
        let first = model.billReserve()
        check("S-079 one click plans the transfer from next month", first.transfer?.amount == first.plan.monthly
              && first.transfer?.date == today.monthStart.adding(months: 1) && first.account === pot && first.isUpToDate)
        yearly.amount = 6_000
        model.save()
        check("S-079 it says when the bills have changed", !model.billReserve().isUpToDate)
        model.planReserve(into: pot)
        let second = model.billReserve()
        let transfers = model.fetch(Entry.self).filter { $0.kind == .transfer && $0.toAccount === pot }
        let next = today.monthStart.adding(months: 1)
        check("S-079 changing it leaves one transfer running", second.isUpToDate && transfers.count == 2
              && transfers.reduce(0) { $0 + $1.total(from: next, to: next.adding(days: 27)) } == second.plan.monthly)

        transfers.forEach(model.context.delete)
        [yearly, monthly].forEach(model.context.delete)
        model.context.delete(bill)
        model.context.delete(pot)
        model.settings.reserveAccount = savedAccount
        model.settings.reserveTransfer = savedTransfer
        model.save()
    }
}
