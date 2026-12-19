import Foundation
import SwiftData
import KeystoneKit

/// S-071: an admin sees everything, a member only their own things, whichever way they try.
extension SelfTest {
    static func runAccess(_ model: AppModel) async {
        guard let touch = model.authenticator as? MemoryAuthenticator else { return check("S-071 the self-test uses the in-memory authenticator", false) }
        touch.answer = true
        let context = model.context, today = Day.today
        let me = Member(name: "Selftest Access One"), other = Member(name: "Selftest Access Two")
        context.insert(me); context.insert(other)
        // The same things three times: the member's, someone else's, and shared. Their names say whose.
        var made: [any PersistentModel] = []
        func add<T: PersistentModel>(_ item: T) -> T { context.insert(item); made.append(item); return item }
        var links: [String: [ItemLink]] = [:]
        for (who, owner) in [("own", me), ("theirs", other), ("shared", nil)] as [(String, Member?)] {
            let name = "Zugriffstest \(who)"
            let entry = add(Entry(summary: name, category: "Groceries", amount: 10, kind: .expense, date: today)); entry.member = owner
            let document = add(Document(title: name, kind: .bill, date: today)); document.member = owner; document.amount = 10; document.dueDate = today
            let policy = add(InsurancePolicy(insurer: name, kind: .other)); policy.member = owner
            let contract = add(Contract(provider: name, kind: .other)); contract.member = owner
            let date = add(ImportantDate(title: name, kind: .other, date: today)); date.member = owner
            let warranty = add(Warranty(item: name, purchased: today)); warranty.member = owner
            let debt = add(Debt(name: name, balance: 10, start: today)); debt.member = owner
            let asset = add(Asset(name: name, kind: .other)); asset.member = owner
            let task = add(TaskItem(title: name, due: today)); task.member = owner
            let pension = add(PensionAccount(name: name, pillar: .pillar3a)); pension.member = owner
            model.save() // an id is only final once saved
            links[who] = [.entry(entry.persistentModelID), .document(document.persistentModelID), .policy(policy.persistentModelID),
                          .contract(contract.persistentModelID), .date(date.persistentModelID), .warranty(warranty.persistentModelID),
                          .debt(debt.persistentModelID), .asset(asset.persistentModelID), .task(task.persistentModelID)]
        }
        model.save()
        func item<T: PersistentModel>(_ type: T.Type, _ who: Int) -> T { made.compactMap { $0 as? T }[who] }

        check("S-071 without sign-ins every link leads somewhere", links.values.joined().allSatisfy { link in
            model.closeForms(); model.open(link); return model.isFormOpen
        })
        model.closeForms()

        // Setting it up.
        check("S-071 a short code is refused", !model.setCode("12345", of: me) && me.codeHash.isEmpty)
        check("S-071 a code is kept only as a hash", model.setCode("selftest one", of: me) && me.accessRole == .member
              && me.codeHash.count == 32 && me.codeHash != Data("selftest one".utf8))
        touch.answer = false
        let refused = await model.setSignIns(on: true)
        check("S-071 sign-ins stay off when Touch ID isn't confirmed", !refused && !model.settings.signInsOn)
        touch.answer = true
        _ = await model.setSignIns(on: true)
        model.sidebar = .netWorth
        model.newEntry()
        model.searchText = "Zugriffstest"
        model.lock()
        check("S-071 signing out closes forms, search and page", model.isLocked && !model.isFormOpen && model.searchText.isEmpty && model.sidebar == .overview)
        model.searchText = "Zugriffstest"
        check("S-071 search finds nothing while signed out", model.searchResults().isEmpty)
        model.open(links["own"]![0])
        check("S-071 links don't open while signed out", !model.isFormOpen)

        // The code.
        let wrong = await model.signIn(me, code: "selftest two")
        check("S-071 a wrong code keeps it closed", wrong == .wrong && model.isLocked && me.codeFailures == 1)
        let noRole = await model.signIn(other, code: "")
        check("S-071 someone without a sign-in can't get in", noRole == .wrong && model.isLocked)
        for _ in 0..<4 { await model.signIn(me, code: "nope nope") }
        let blocked = await model.signIn(me, code: "selftest one")
        check("S-071 after five wrong codes even the right one waits", model.isLocked && blocked != .open && blocked != .wrong)
        let opened = await model.signIn(me, code: "selftest one", now: .now.addingTimeInterval(60))
        check("S-071 the right code opens it after the wait", opened == .open && !model.isLocked && model.isRestricted && me.codeFailures == 0)

        // Places, tabs, settings.
        for place in SidebarItem.allCases {
            model.sidebar = place
            let right = place.isOpenToMembers ? model.sidebar == place : model.sidebar == .overview
            if !right { check("S-071 \(place.rawValue) is open or closed to members as decided", false) }
        }
        check("S-071 household totals, plans, taxes and notes are closed to a member",
              ![SidebarItem.handleIt, .netWorth, .planning, .taxes, .notes].contains(where: model.isOpen))
        model.show(.planFor65)
        check("S-071 closed tabs don't open", model.tab(of: .retirement) == .pensionAccounts && model.tabs(of: .retirement) == [.pensionAccounts])
        model.transactionsTab = .year
        check("S-071 the year and transfers are closed", model.transactionsTab == .income && !model.transactionTabs.contains(.transfers))
        check("S-071 a member's settings are only the look", model.settingsTabs == [.appearance])
        model.show(person: nil)
        let everyone = model.personView
        model.show(person: other)
        check("S-071 a member can't show everyone or someone else", everyone == me.persistentModelID && model.personView == me.persistentModelID)
        model.householdMember = other.persistentModelID
        check("S-071 Household shows only their own page", model.shownMember === me)

        // Finding and opening.
        // With debt names shown (S-082), so a debt that shouldn't be found would be noticed.
        let namesShown = model.settings.showsDebtNames
        model.settings.showsDebtNames = true
        let found = model.searchItems().filter { $0.title.contains("Zugriffstest") || $0.detail.contains("Zugriffstest") }.map(\.target)
        model.settings.showsDebtNames = namesShown
        check("S-071 search finds their own things", links["own"]!.allSatisfy(found.contains))
        check("S-071 search finds nothing of anyone else, and nothing shared",
              !(links["theirs"]! + links["shared"]!).contains(where: found.contains) && model.searchItems().allSatisfy { model.mayOpen($0.target) })
        func opens(_ link: ItemLink) -> Bool { model.closeForms(); model.open(link); return model.isFormOpen }
        check("S-071 every link of their own opens", links["own"]!.allSatisfy(opens))
        check("S-071 no link of someone else's or shared opens", !(links["theirs"]! + links["shared"]!).contains(where: opens))
        model.closeForms()
        let lines = model.needsAttention(), attention = lines.compactMap(\.target)
        let words = lines.map { $0.title + $0.detail }.joined()
        check("S-071 Needs Your Attention and This Week hold only their own", attention.allSatisfy(model.mayOpen)
              && attention.contains(links["own"]![1]) && words.contains("Zugriffstest own") && !words.contains("theirs") && !words.contains("shared")
              && !model.thisWeek().days.flatMap(\.items).contains { $0.title.contains("theirs") || $0.title.contains("shared") })

        // Forms on other people's things, asked for directly.
        for who in [1, 2] {
            model.edit(item(Entry.self, who)); let entry = model.isFormOpen; model.closeForms()
            model.edit(item(Document.self, who)); let document = model.isFormOpen; model.closeForms()
            model.edit(item(PensionAccount.self, who)); let pension = model.isFormOpen; model.closeForms()
            model.newStatement(for: item(PensionAccount.self, who)); let statement = model.isFormOpen; model.closeForms()
            model.edit(item(Debt.self, who)); let debt = model.isFormOpen; model.closeForms()
            check("S-071 forms on \(who == 1 ? "someone else's" : "shared") things don't open", !(entry || document || pension || statement || debt))
        }
        model.edit(other)
        check("S-071 someone else's profile doesn't open", !model.isFormOpen)

        // Adding and changing.
        model.newEntry()
        model.entryForm?.summary = "Zugriffstest neu"
        model.entryForm?.amountText = "12"
        model.entryForm?.member = other.persistentModelID
        model.saveEntryForm()
        let added = model.fetch(Entry.self).first { $0.summary == "Zugriffstest neu" }
        check("S-071 what a member adds is theirs, whatever the form was told", added?.member === me)
        if let added { made.append(added) }
        model.quickTask.title = "Zugriffstest Aufgabe"
        model.quickTask.member = other.persistentModelID
        let task = model.addQuickTask()
        check("S-071 a quick task is theirs too", task?.member === me)
        if let task { made.append(task) }
        check("S-071 no accounts, transfers, goals, members or notes", !NewThing.allCases.filter { !$0.isOpenToMembers }.contains(where: model.canCreate))

        // What only an admin does.
        model.importStatement(); model.showImport = true; model.newAccount(inSettings: false); model.newMember()
        model.cancelUnknown(recipient: "Selftest", member: nil)
        check("S-071 imports, accounts, members and letters don't open", !model.pickingStatement && !model.showImport
              && model.accountSheet == nil && model.caseSheet == nil && !model.isFormOpen)
        let off = await model.setSignIns(on: false)
        model.setRole(.admin, of: me)
        check("S-071 a member can't turn sign-ins off or change roles", !off && model.settings.signInsOn && me.accessRole == .member
              && !model.setCode("another code", of: other))

        // Outside the window.
        let widget = model.widgetData()
        check("S-071 the widget keeps titles and amounts to itself", !String(describing: widget).contains("Zugriffstest"))

        // Back to the admin.
        model.lock()
        check("S-071 nothing can be undone after signing out", model.undoManager?.canUndo != true && model.notice == nil)
        await model.unlock()
        check("S-071 Touch ID opens everything", !model.isRestricted && !model.isLocked
              && (links["own"]! + links["theirs"]! + links["shared"]!).allSatisfy(opens) && model.isOpen(.netWorth))
        model.closeForms()
        model.setRole(.admin, of: me)
        model.lock()
        _ = await model.signIn(me, code: "selftest one")
        check("S-071 a second admin sees everything with their code", !model.isLocked && !model.isRestricted && model.mayRead(nil))
        _ = await model.setSignIns(on: false)
        model.lock()
        check("S-071 with sign-ins off, nothing locks", !model.isLocked)

        for item in made { context.delete(item) }
        context.delete(me); context.delete(other)
        model.personView = nil
        model.householdMember = nil
        model.save()
    }
}
