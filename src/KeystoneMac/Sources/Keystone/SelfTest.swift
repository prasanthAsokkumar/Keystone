import AppKit
import SwiftData
import KeystoneKit

/// Self-test for agents: runs the app's real functions on a test store,
/// prints PASS or FAIL per check, and quits with exit code 0 or 1.
///   APP_STORE=/tmp/Keystone-self.store ~/Applications/Keystone.app/Contents/MacOS/Keystone --selftest
/// (tools/selftest.sh does this.) Add a check for every story with logic.
@MainActor
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0

    static func runIfRequested(model: AppModel) {
        guard requested else { return }
        // Print each line at once, so a crash keeps the lines before it.
        setvbuf(stdout, nil, _IOLBF, 0)
        guard Store.isOverridden else {
            print("SELFTEST refused: set APP_STORE to a file in /tmp")
            finish(code: 1)
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            await run(model)
            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    /// One block per story of M1. Each uses the same functions the menus and forms call.
    private static func run(_ model: AppModel) async {
        let today = Day.today
        func entries() -> [Entry] { model.fetch(Entry.self) }

        // S-001 Add a bank account
        model.newAccount()
        model.accountSheet?.name = "Household Account"
        model.accountSheet?.balanceText = "1'234.50"
        let household = model.saveAccountSheet()
        check("S-001 an account is added", household != nil && model.accounts.count == 1)
        check("S-001 balance today is what was typed", household.map { model.ledger().balance(of: $0) } == Decimal(string: "1234.50"))
        let reopened = (try? ModelContext(model.container).fetchCount(FetchDescriptor<Account>())) ?? 0
        check("S-001 the account is saved to the store", reopened == 1)
        model.newAccount()
        check("S-001 an account needs a name", model.saveAccountSheet() == nil && model.accountSheet?.nameError != nil)
        model.accountSheet = nil

        // S-002 Add a one-time income or expense
        model.sidebar = .transactions
        model.transactionsTab = .expenses
        model.newEntry()
        check("S-002 New Entry on Expenses starts an expense", model.entryForm?.kind == .expense)
        model.entryForm?.account = nil
        model.entryForm?.summary = "Dentist"
        model.entryForm?.amountText = "340"
        model.entryForm?.category = "medical COSTS"
        model.entryForm?.date = today.date()
        let dentist = model.saveEntryForm()
        check("S-002 the entry is added", dentist != nil && entries().count == 1)
        check("S-002 the form stays open and empty", model.entryForm != nil && model.entryForm?.summary == "" && model.entryForm?.editing == nil)
        check("S-002 a typed built-in category is stored in English", dentist?.category == "Medical costs")
        check("S-002 an entry without an account comes off the first one",
              household.map { model.ledger().balance(of: $0) } == Decimal(string: "894.50"))
        model.entryForm?.amountText = "0"
        check("S-002 an amount above zero is needed", model.saveEntryForm() == nil && model.entryForm?.showErrors == true)
        model.entryForm = nil

        // S-003 Add a recurring entry
        model.newEntry(kind: .expense)
        model.entryForm?.summary = "Rent"
        model.entryForm?.amountText = "2450"
        model.entryForm?.recurrence = .monthly
        model.entryForm?.date = Day(today.year, 1, 31).date()
        model.entryForm?.hasEnd = true
        model.entryForm?.endDate = Day(today.year, 1, 1).date()
        check("S-003 an end before the start is refused", model.saveEntryForm() == nil && model.entryForm?.endError != nil)
        model.entryForm?.hasEnd = false
        let rent = model.saveEntryForm()
        check("S-003 a monthly expense opens the Recurring tab", rent != nil && model.transactionsTab == .recurring)
        model.entryForm = nil

        // S-004 Move money between accounts
        model.newAccount()
        model.accountSheet?.name = "Savings"
        model.accountSheet?.kind = .savings
        model.accountSheet?.balanceText = "10000"
        let savings = model.saveAccountSheet()
        let cashBefore = model.ledger().cashToday
        model.newEntry(kind: .transfer)
        check("S-004 a transfer goes from the first account to the second",
              model.entryForm?.account == household?.persistentModelID && model.entryForm?.toAccount == savings?.persistentModelID)
        model.entryForm?.amountText = "800"
        model.entryForm?.date = today.date()
        let transfer = model.saveEntryForm()
        model.entryForm = nil
        check("S-004 the transfer opens the Transfers tab", transfer != nil && model.transactionsTab == .transfers)
        check("S-004 a transfer changes both balances", savings.map { model.ledger().balance(of: $0) } == 10_800)
        check("S-004 a transfer leaves cash today as it was", model.ledger().cashToday == cashBefore)
        check("S-004 Transfers shows only with two accounts", TransactionsTab.visible(accounts: 1).contains(.transfers) == false)

        // S-005 Tabs
        check("S-005 one-time expenses are on Expenses, recurring ones on Recurring",
              dentist.map(TransactionsTab.expenses.lists) == true && rent.map(TransactionsTab.recurring.lists) == true)

        // S-006 Edit or delete an entry, with Undo
        if let dentist {
            model.edit(dentist)
            model.entryForm?.amountText = "360"
            model.saveEntryForm()
            check("S-006 Save changes the entry and closes the form", dentist.amount == 360 && model.entryForm == nil)
            let count = entries().count
            model.delete([dentist])
            check("S-006 Delete removes the entry", entries().count == count - 1)
            check("S-006 a notice offers Undo", model.notice?.undo != nil)
            model.notice?.undo?()
            let back = entries().first { $0.summary == "Dentist" }
            check("S-006 Undo brings the entry back unchanged",
                  back?.amount == 360 && back?.category == "Medical costs" && back?.date == today && entries().count == count)
        }

        // S-007 Cash today and how long the money lasts
        let summary = model.ledger().summary
        check("S-007 without income the money runs out", summary.zeroCashDate != nil && summary.status != .healthy)

        // S-009 Match Bank Balance
        if let savings {
            model.matchBalance(of: savings, to: 30_800)
            check("S-009 the balance is matched", model.ledger().balance(of: savings) == 30_800)
            model.notice?.undo?()
            check("S-009 Undo puts the balance back", model.ledger().balance(of: savings) == 10_800)
        }

        // S-008 Import from Earlier Keystone (a /tmp copy of the made-up Meier database)
        if let url = AppModel.earlierURL, let before = try? Data(contentsOf: url) {
            do {
                let data = try await AppModel.readEarlier()
                model.importEarlier(data)
                let ledger = model.ledger(today: Day(2026, 12, 4))
                check("S-008 members, accounts and entries are imported",
                      model.fetch(Member.self).count == 3 && model.accounts.count == 3 && entries().count == 13)
                // 98'180 from the entries, less the car loan's 13 payments of 450 since Nov 2025, as the earlier app counts them.
                check("S-008 cash today equals the earlier app's", ledger.cashToday == 92_330, "\(ledger.cashToday)")
                check("S-008 the financial year comes along", model.settings.financialYearStartMonth == 4)
                model.importEarlier(try await AppModel.readEarlier())
                check("S-008 importing again gives no doubles", entries().count == 13 && model.accounts.count == 3)
                check("S-008 debts come along", model.fetch(Debt.self).map(\.name) == ["Car loan"]
                      && model.fetch(Debt.self).first?.repayment == .monthly)
                let earlier = try await AppModel.readEarlier()
                check("S-008 the other areas come along, once", areaCounts(model) == Self.fixtureAreas, "\(areaCounts(model))")
                check("S-008 members' details come along", model.fetch(Member.self).first { $0.name == "Lukas Meier" }?.phone == "079 000 00 01")
                check("S-008 nothing is missing right after an import", model.missingCount(in: earlier) == 0)
                let filed = "Lukas Meier/2026/Bill/2026-11-01 Selftest bill.txt"
                check("S-008 a document's file is copied over", model.filer.exists(filed))
                try? FileManager.default.removeItem(at: model.filer.url(filed))
                model.copyMissingEarlierFiles(earlier)
                check("S-008 a file that couldn't be copied is copied at a later launch", model.filer.exists(filed))
                let entriesBefore = entries().count
                removeAreas(model)
                model.undoManager?.removeAllActions()
                model.addMissing(earlier)
                check("S-008 Add What's Missing brings back only what's missing",
                      areaCounts(model) == Self.fixtureAreas && model.fetch(Debt.self).count == 1
                      && entries().count == entriesBefore && model.accounts.count == 3, "\(areaCounts(model))")
                check("S-008 a policy keeps its paper, a statement its letter",
                      model.fetch(InsurancePolicy.self).contains { $0.paper != nil } || !earlier.rows("Insurance").contains { $0.int("DocumentId") != nil })
                model.addMissing(earlier)
                check("S-008 adding again gives no doubles", areaCounts(model) == Self.fixtureAreas && model.fetch(Debt.self).count == 1)
                model.notice?.undo?()
                check("S-008 Undo takes the added things out", areaCounts(model).values.allSatisfy { $0 == 0 } && model.fetch(Debt.self).isEmpty)
                model.undoManager?.removeAllActions()
                model.settings.earlierDebtsAdded = false
                model.settings.earlierAreasAdded = false
                await model.addEarlierOnce()
                check("S-008 at launch what's missing comes in once", areaCounts(model) == Self.fixtureAreas && model.fetch(Debt.self).count == 1)
                model.notice?.undo?()
                await model.addEarlierOnce()
                check("S-008 things taken out again don't come back at the next launch",
                      areaCounts(model).values.allSatisfy { $0 == 0 } && model.fetch(Debt.self).isEmpty)
                model.undoManager?.removeAllActions()
                check("S-008 the earlier database is unchanged", (try? Data(contentsOf: url)) == before)
            } catch {
                check("S-008 the earlier database can be read", false, "\(error)")
            }
        } else {
            print("SKIP S-008: set APP_EARLIER_DB (tools/selftest.sh does)")
        }
        await runM2(model)
        await runM3(model)
        await runReminders(model)
        await runM4(model)
        await runM5(model)
        await runM6(model)
        await runUndo(model)
        await runM7(model)
        await runM8(model)
    }

    static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    /// Quits through NSApp.terminate, never exit(), and closes sheets first:
    /// an open sheet refuses terminate, and the run would wait forever.
    static func finish(code: Int32) {
        exitCode = code
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        NSApp.terminate(nil)
    }
}
