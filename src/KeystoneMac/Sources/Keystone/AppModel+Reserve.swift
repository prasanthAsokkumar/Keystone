import Foundation
import SwiftData
import KeystoneKit

/// The big bills reserve as the page shows it (S-079).
struct ReserveState {
    let plan: BillReserve
    let account: Account?
    /// What the chosen account holds today; it may hold other savings too.
    let balance: Decimal
    /// The monthly transfer planned into it.
    let transfer: Entry?

    var missingToday: Decimal { account == nil ? 0 : max(0, plan.neededToday - balance) }
    var isUpToDate: Bool { transfer?.amount == plan.monthly }
}

extension AppModel {
    func billReserve(today: Day = .today) -> ReserveState {
        let ledger = ledger(today: today)
        // What comes every month is paid from the month's money, and debts have their own plan.
        let records = ledger.records.filter { $0.kind == .expense && $0.recurrence != .monthly && !$0.isDebtPayment }
        var bills = Schedule.expand(records, from: today.adding(days: 1), to: today.adding(months: 12))
            .map { PlannedBill(name: $0.entry.description, amount: $0.amount, date: $0.date) }
        // Open bills that aren't an expense yet; overdue ones are needed today.
        for bill in fetch(Document.self) where bill.isOpenBill {
            if bill.hasInstalments {
                bills += bill.partsInOrder.filter { $0.paidOn == nil && $0.expense == nil }
                    .map { PlannedBill(name: bill.title, amount: $0.amount, date: $0.dueDate) }
            } else if bill.expense == nil {
                bills.append(PlannedBill(name: bill.title, amount: bill.amount ?? 0, date: bill.dueDate ?? today))
            }
        }
        let account = accounts.first { $0.uuid.uuidString == settings.reserveAccount }
        let transfer = fetch(Entry.self).first { entry in
            entry.uuid.uuidString == settings.reserveTransfer && entry.kind == .transfer && account != nil && entry.toAccount === account
                && (entry.endDate.map { $0 >= today.monthStart.adding(months: 1) } ?? true)
        }
        return ReserveState(plan: BillReserve(bills, today: today), account: account,
                            balance: account.map { ledger.balance(of: $0) } ?? 0, transfer: transfer)
    }

    /// Where the reserve can be kept: any account but the main one and credit cards.
    var reserveAccounts: [Account] { accounts.dropFirst().filter { $0.kind != .creditCard } }

    /// Plans the monthly transfer from the main account from next month on. An earlier one ends this month, so past
    /// months keep their amounts.
    func planReserve(into account: Account, today: Day = .today) {
        let state = billReserve(today: today)
        guard state.plan.monthly > 0, let main = accounts.first, main !== account else { return }
        let oldAccount = settings.reserveAccount, oldTransfer = settings.reserveTransfer
        let next = today.monthStart.adding(months: 1)
        let earlier = state.transfer.map { stop($0, on: next.adding(days: -1)) }
        let entry = Entry(summary: String(localized: "For big bills"), amount: state.plan.monthly, kind: .transfer, recurrence: .monthly,
                          date: next, account: main, toAccount: account)
        context.insert(entry)
        settings.reserveAccount = account.uuid.uuidString
        settings.reserveTransfer = entry.uuid.uuidString
        save()
        let id = entry.uuid
        registerUndo(String(localized: "Add Transfer"),
                     notice: String(localized: "\(Money.text(entry.amount)) a month from \(main.name) to \(account.name), from \(Formats.date(next))")) { model in
            model.fetch(Entry.self).filter { $0.uuid == id }.forEach(model.context.delete)
            earlier?(model)
            model.settings.reserveAccount = oldAccount
            model.settings.reserveTransfer = oldTransfer
            model.save()
            model.notice = nil
        }
    }
}
