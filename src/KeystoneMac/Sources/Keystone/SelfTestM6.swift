import AppKit
import Foundation
import SwiftData
import KeystoneKit

/// M6's checks, one block per story, after M5's.
extension SelfTest {
    static func runM6(_ model: AppModel) async {
        runDocumentsFolder(model)
        await runFolderTransfer(model)
        runDrops(model)
        runScenario(model)
        await runLocalAI(model)
        await runPolicyPapers(model)
        await runLivePrices(model)
        runCardLayout(model)
        runWidget(model)
        await runRecordPapers(model)
        await runFormFromEveryPage(model)
    }

    /// Whether the window's side panel (the inspector) is expanded on screen, whatever the model says.
    static var inspectorPanelShown: Bool { InspectorPanel.isShown }

    /// Whether the side panel is expanded once it has settled: on a busy Mac the panel of the form before can report
    /// "collapsed" late, and Keystone then opens it again, so one early look could catch it in between.
    static func panelSettlesShown() async -> Bool {
        for _ in 0..<20 where !inspectorPanelShown { try? await Task.sleep(for: .milliseconds(100)) }
        return inspectorPanelShown
    }

    /// A paper opened from any page keeps its form open on Documents (found while testing S-065).
    static func runFormFromEveryPage(_ model: AppModel) async {
        let url = FileManager.default.temporaryDirectory.appending(path: "Selftest form \(UUID().uuidString.prefix(6)).txt")
        try? Data("Selftest form \(UUID())".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        var closed: [String] = []
        let wasOn = model.settings.aiOn
        model.settings.aiOn = true
        model.aiOverride = CannedAI(reply: CannedAI.dentist)
        defer { model.settings.aiOn = wasOn; model.aiOverride = nil }
        for page in SidebarItem.allCases where page != .documents {
            model.closeForms()
            model.sidebar = page
            try? await Task.sleep(for: .seconds(0.6))
            model.newDocument(file: url)
            await model.aiTask?.value
            try? await Task.sleep(for: .seconds(0.6))
            if model.documentForm?.file != url { closed.append("\(page.rawValue) (no form)") } else if !(await panelSettlesShown()) { closed.append("\(page.rawValue) (panel hidden)") }
        }
        model.closeForms()
        model.sidebar = .overview
        try? await Task.sleep(for: .seconds(0.6))
        model.newShoppingItem()
        let typing = { NSApp.windows.contains { $0.firstResponder is NSTextView } }
        for _ in 0..<20 where !typing() { try? await Task.sleep(for: .milliseconds(100)) }
        check("S-087 New Shopping Item from another page puts the cursor in the field", typing())
        check("S-065 a document opened from any page keeps its form open (closed from: \(closed.joined(separator: ", ")))", closed.isEmpty)
        // As after filing a policy: the form closes and the page changes at the same moment, then a paper is opened.
        var after: [String] = []
        for page in SidebarItem.allCases where page != .documents {
            model.sidebar = .documents
            model.newDocument(file: url)
            try? await Task.sleep(for: .seconds(0.6))
            model.closeForms()
            model.sidebar = page
            try? await Task.sleep(for: .seconds(0.6))
            model.newDocument(file: url)
            try? await Task.sleep(for: .seconds(0.6))
            if model.documentForm?.file != url { after.append("\(page.rawValue) (no form)") } else if !(await panelSettlesShown()) { after.append("\(page.rawValue) (panel hidden)") }
        }
        // The race itself: a form opens while the panel of the one before is still closing.
        var raced = 0
        for _ in 0..<3 {
            model.sidebar = .documents
            model.newDocument(file: url)
            try? await Task.sleep(for: .seconds(0.8))
            model.closeForms()
            try? await Task.sleep(for: .seconds(0.05))
            model.newEntry()
            try? await Task.sleep(for: .seconds(1.2))
            if model.entryForm == nil { raced += 1 } else if !(await panelSettlesShown()) { raced += 1 }
        }
        check("S-065 a form opened while the last one's panel is closing stays open and shown (\(raced) of 3 lost)", raced == 0)
        model.closeForms()
        check("S-065 a paper opened after a form closed with a page change keeps its form (closed from: \(after.joined(separator: ", ")))", after.isEmpty)
        // A busy Mac: the panel's report for the form before arrives 1.5 s after the next form opened.
        model.newEntry()
        try? await Task.sleep(for: .seconds(1.5))
        model.panelReported(shown: false)
        try? await Task.sleep(for: .seconds(0.8))
        let lateShown = await panelSettlesShown()
        check("S-065 a late report from the panel of the form before keeps the form open and shown", model.entryForm != nil && lateShown)
        model.toggleInspector()
        check("S-065 Hide Inspector still closes the form", model.entryForm == nil)
    }

    /// S-065 A filed contract, ID or receipt opens its Contracts & Dates form, filled in from the paper.
    static func runRecordPapers(_ model: AppModel) async {
        let wasOn = model.settings.aiOn
        model.settings.aiOn = true
        model.save()
        let next = Day.today.year + 1
        func file(_ reply: String?, _ name: String, kind: DocumentKind = .other) async -> Document? {
            model.aiOverride = reply.map { CannedAI(reply: $0) }
            if reply == nil { model.settings.aiOn = false }
            defer { model.settings.aiOn = true }
            let url = FileManager.default.temporaryDirectory.appending(path: "\(name) \(UUID().uuidString.prefix(6)).txt")
            try? Data("Selftest record \(name) \(UUID())".utf8).write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            model.newDocument(file: url)
            await model.aiTask?.value
            if reply == nil { model.documentForm?.kind = kind }
            return model.saveDocumentForm()
        }
        let contractPaper = await file(#"{"type":"contract","title":"Mobile subscription","sender":"Selftestcom AG","date":"\#(next - 1)-11-01","amount":0,"due_date":"","record":"contract","record_kind":"mobile","reference":"CU-4471","cost":45.5,"frequency":"monthly","end_date":"\#(next)-10-31","notice_months":2,"item":"","person":""}"#, "Vertrag")
        let contract = model.contractForm
        check("S-065 a filed contract opens the contract form, filled in", contract?.editing == nil && contract?.provider == "Selftestcom AG"
              && contract?.kind == .mobile && contract?.costText == Money.number(Decimal(string: "45.5")!)
              && contract?.termEnd == Day(next, 10, 31).date() && contract?.noticeMonths == 2 && contract?.customerNumber == "CU-4471")
        try? await Task.sleep(for: .seconds(1.2))
        check("S-065 the filled-in form shows in the side panel", model.contractForm != nil && inspectorPanelShown)
        let saved = model.saveContractForm()
        check("S-065 saving it adds the contract", saved?.provider == "Selftestcom AG" && contractPaper != nil)

        _ = await file(#"{"type":"letter","title":"Passport","sender":"Passbüro Basel","date":"\#(next - 1)-01-10","amount":0,"due_date":"","record":"date","record_kind":"passport","reference":"","cost":0,"frequency":"once","end_date":"\#(next + 9)-01-09","notice_months":0,"item":"","person":""}"#, "Pass")
        check("S-065 an ID opens the important date form with its expiry", model.dateForm?.kind == .passport
              && model.dateForm?.date == Day(next + 9, 1, 9).date())
        model.closeForms()

        _ = await file(#"{"type":"invoice","title":"Receipt","sender":"Selftest Elektro","date":"\#(next - 1)-03-14","amount":899,"due_date":"","record":"warranty","record_kind":"","reference":"","cost":899,"frequency":"once","end_date":"","notice_months":0,"item":"Dishwasher Selftest 4","person":""}"#, "Quittung")
        check("S-065 a receipt opens the warranty form with the item, store and price", model.warrantyForm?.item == "Dishwasher Selftest 4"
              && model.warrantyForm?.store == "Selftest Elektro" && model.warrantyForm?.priceText == "899.00"
              && model.warrantyForm?.receipt != nil)
        model.closeForms()

        _ = await file(nil, "Selftestcom Vertrag", kind: .contract)
        check("S-065 without the AI, a paper filed as a contract opens the contract form", model.contractForm != nil)
        model.closeForms()

        if let saved { model.context.delete(saved) }
        model.delete([contractPaper].compactMap { $0 } + model.fetch(Document.self).filter {
            ["Passbüro Basel", "Selftest Elektro"].contains($0.sender) || $0.title.hasPrefix("Selftestcom Vertrag")
        })
        model.aiOverride = nil
        model.settings.aiOn = wasOn
        model.save()
    }

    /// S-064 Keystone writes the widget's summary next to its database; titles stay out while the lock is on.
    static func runWidget(_ model: AppModel) {
        let today = Day.today
        let before = model.widgetData()
        let task = TaskItem(title: "Selftest widget task", due: today.adding(days: -2))
        let appointment = Appointment(title: "Selftest widget appointment", start: Date.now.addingTimeInterval(3_600),
                                      end: Date.now.addingTimeInterval(7_200))
        let far = Appointment(title: "Selftest far appointment", start: Date.now.addingTimeInterval(40 * 86_400),
                              end: Date.now.addingTimeInterval(40 * 86_400 + 3_600))
        model.context.insert(task)
        model.context.insert(appointment)
        model.context.insert(far)
        model.save()
        let data = model.widgetData()
        check("S-064 an open task counts, overdue when its day has passed",
              data.tasks.count == before.tasks.count + 1 && data.tasks.overdue == before.tasks.overdue + 1)
        check("S-064 appointments of the next 14 days are listed, later ones not",
              data.appointments.count == before.appointments.count + 1
              && data.appointments.items.contains { $0.title == "Selftest widget appointment" })
        check("S-064 every label is there in the app's language", WidgetData.labelKeys.allSatisfy { data.labels[$0] != nil })
        let wasLocked = model.settings.lockOn
        model.settings.lockOn = true
        let locked = model.widgetData()
        check("S-064 with the app lock on, counts stay and titles go", locked.detailsHidden && locked.tasks.count == data.tasks.count
              && (locked.tasks.items + locked.bills.items + locked.appointments.items).allSatisfy { $0.title.isEmpty })
        model.settings.lockOn = wasLocked
        model.writeWidget()
        let written = (try? Data(contentsOf: model.widgetFile)).flatMap { try? JSONDecoder().decode(WidgetData.self, from: $0) }
        check("S-064 the summary is written next to the test database", model.widgetFile.path.hasPrefix("/tmp")
              || model.widgetFile.path.hasPrefix("/private/tmp") ? written?.tasks.count == data.tasks.count : false)
        model.context.delete(task)
        model.context.delete(appointment)
        model.context.delete(far)
        model.save()
    }

    /// S-063 Overview and Insurance cards move and fold; the layout is kept with the household.
    static func runCardLayout(_ model: AppModel) {
        let before = model.settings.pageLayout
        let shown = ["week", "attention", "money", "comingUp", "cash"]
        model.moveSection("cash", by: -1, on: .overview, shown: shown)
        check("S-063 Move Up puts a card before the one above it",
              model.pageLayout(.overview).arranged(LayoutPage.overview.sections).filter(shown.contains) == ["week", "attention", "money", "cash", "comingUp"])
        model.toggleFold("attention", on: .overview)
        check("S-063 a folded card is remembered", model.pageLayout(.overview).folded == ["attention"])
        let fresh = ModelContext(model.container)
        let saved = (try? fresh.fetch(FetchDescriptor<HouseholdSettings>()))?.first?.pageLayout ?? []
        check("S-063 the layout is saved", PageLayouts.read(saved, page: .overview) == model.pageLayout(.overview))
        check("S-063 Insurance keeps its own layout", model.pageLayout(.insurance) == PageLayouts.read(before, page: .insurance))
        model.undoManager?.removeAllActions()
        model.resetLayout(of: .overview)
        check("S-063 Reset Card Layout puts the first order back", model.pageLayout(.overview).isDefault)
        model.notice?.undo?()
        check("S-063 Undo brings the user's layout back", model.pageLayout(.overview).folded == ["attention"])
        model.settings.pageLayout = before
        model.save()
    }

    /// S-062 With live prices on, shares and crypto with a symbol are valued at today's price in francs.
    static func runLivePrices(_ model: AppModel) async {
        let today = Day.today
        let wasOn = model.settings.livePrices
        let share = Asset(name: "Selftest Shares", kind: .shares)
        share.symbol = "SELF.SW"
        let coin = Asset(name: "Selftest Coin", kind: .crypto)
        coin.symbol = "BTC"
        let odd = Asset(name: "Selftest Unknown", kind: .shares)
        odd.symbol = "NOPE"
        for (asset, units) in [(share, Decimal(10)), (coin, Decimal(string: "0.5")!), (odd, Decimal(1))] {
            model.context.insert(asset)
            let line = AssetUnit(date: today.adding(days: -30), units: units)
            model.context.insert(line)
            line.asset = asset
            // Units still to vest don't count yet.
            let later = AssetUnit(date: today.adding(days: 30), units: 100)
            model.context.insert(later)
            later.asset = asset
        }
        let unitless = Asset(name: "Selftest Coin Without Units", kind: .crypto)
        unitless.symbol = "ETH"
        model.context.insert(unitless)
        model.record(1_234, on: today.adding(days: -3), for: unitless)
        model.save()
        model.priceFeedOverride = SelfTestPrices()
        defer { model.priceFeedOverride = nil }

        model.settings.livePrices = false
        await model.updatePrices(force: true)
        check("S-062 nothing is fetched while live prices are off", share.values.isEmpty && model.lastPriceFetch == nil)
        model.settings.livePrices = true
        await model.updatePrices(force: true)
        check("S-062 a share is valued at units held today × the price in francs",
              share.value(on: today) == 900 && share.lastPrice == 100 && share.priceCurrency == "USD" && share.lastPriceCHF == 90)
        check("S-062 crypto is valued at its price in francs", coin.value(on: today) == 25_000)
        check("S-062 a symbol without a price is named and keeps its value", odd.values.isEmpty
              && model.priceProblem && (model.priceStatus ?? "").contains("NOPE"))
        check("S-062 without units the value entered by hand stays", unitless.value(on: today) == 1_234 && unitless.values.count == 1)
        check("S-062 each fetch writes one value for today", share.values.filter { $0.date == today }.count == 1)
        await model.updatePrices(force: true)
        check("S-062 fetching again replaces today's value", share.values.filter { $0.date == today }.count == 1)
        let fetched = model.lastPriceFetch
        await model.updatePrices(force: false)
        check("S-062 opening the page again within 10 minutes doesn't fetch", model.lastPriceFetch == fetched)
        check("S-062 assets at a live price count in net worth", model.assetsWorth(on: today) >= 25_900)

        for asset in [share, coin, odd, unitless] { model.context.delete(asset) }
        model.settings.livePrices = wasOn
        model.priceStatus = nil
        model.priceProblem = false
        model.lastPriceFetch = nil
        model.save()
    }

    /// S-057 Choosing another documents folder counts the filed papers it lacks and moves nothing.
    static func runDocumentsFolder(_ model: AppModel) {
        let filer = model.filer
        let filedPaths = model.fetch(Document.self).map(\.path).filter { filer.exists($0) }
        let empty = FileManager.default.temporaryDirectory.appending(path: "keystone-selftest-folder-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: empty) }
        let away = model.documentsFolderChange(to: empty)
        check("S-057 an empty folder counts every filed paper as missing",
              !filedPaths.isEmpty && away.missing >= filedPaths.count && away.losesFiles)
        check("S-057 checking a folder moves nothing", filedPaths.allSatisfy(filer.exists)
              && ((try? FileManager.default.contentsOfDirectory(atPath: empty.path)) ?? ["x"]).isEmpty)
        let here = model.documentsFolderChange(to: model.documentsRoot)
        check("S-057 the current folder has every paper whose file exists", here.filed - here.missing >= filedPaths.count)
    }

    /// S-058 Drops on the sidebar and the Move To menus change the right field, and Undo puts it back.
    static func runDrops(_ model: AppModel) {
        let entry = Entry(summary: "Selftest dentist", amount: 180, kind: .expense, date: .today)
        entry.category = "Medical costs"
        model.context.insert(entry)
        model.save()
        let text = DragPayload.text("entry", [entry.uuid])
        check("S-058 an entry dropped on Insurance becomes Other insurance",
              model.drop([text], on: .insurance) && entry.category == "Other insurance")
        check("S-058 an entry can't be dropped on Notes", !model.drop([text], on: .notes))
        model.notice?.undo?()
        check("S-058 Undo puts the category back", entry.category == "Medical costs")
        model.move([entry], to: .recurring)
        check("S-058 Move To Recurring makes it monthly", entry.recurrence == .monthly && entry.kind == .expense)
        model.move([entry], to: .income)
        check("S-058 Move To Income keeps the repeat; an expense-only category becomes Other",
              entry.kind == .income && entry.recurrence == .monthly && entry.category == "Other")
        model.context.delete(entry)

        let filed = model.fetch(Document.self).filter { !$0.path.isEmpty && model.filer.exists($0.path) }
        if let paper = filed.first(where: { !$0.isInsurancePaper }) {
            let payload = DragPayload.text("document", [paper.uuid])
            check("S-058 a document dropped on Insurance is an insurance paper",
                  model.drop([payload], on: .insurance) && paper.section == .insurance && paper.isInsurancePaper)
            check("S-058 dropped on Documents it is neither", model.drop([payload], on: .documents)
                  && !paper.isInsurancePaper && !paper.isTaxPaper)
            paper.section = .auto
        } else {
            check("S-058 the seed has a filed paper that isn't about insurance", false)
        }
        let members = model.fetch(Member.self)
        if let paper = filed.first(where: { $0.member != nil }), let other = members.first(where: { $0 != paper.member }) {
            let before = (paper.member, paper.path)
            model.give([paper], to: other)
            check("S-058 a document given to another member is filed in their folder",
                  paper.member == other && paper.path.hasPrefix(other.name + "/") && model.filer.exists(paper.path)
                  && !model.filer.exists(before.1))
            model.notice?.undo?()
            check("S-058 Undo files it back", paper.member == before.0 && paper.path == before.1 && model.filer.exists(before.1))
        } else {
            check("S-058 the seed has a member's paper and a second member", false)
        }

        let day = Day.today.adding(days: 3)
        let tasks = ["Selftest A", "Selftest B", "Selftest C"].enumerated().map { index, title in
            let task = TaskItem(title: title, due: day)
            task.createdAt = .now.addingTimeInterval(Double(index))
            model.context.insert(task)
            return task
        }
        let later = TaskItem(title: "Selftest later", due: day.adding(days: 1))
        model.context.insert(later)
        model.save()
        var shown = AppModel.ordered(model.fetch(TaskItem.self))
        check("S-058 a task dropped on another due the same day takes its place",
              model.dropTask(tasks[2].dragKey, onto: tasks[0], in: shown)
              && AppModel.ordered(model.fetch(TaskItem.self)).filter { $0.due == day }.map(\.title) == ["Selftest C", "Selftest A", "Selftest B"])
        shown = AppModel.ordered(model.fetch(TaskItem.self))
        check("S-058 a task can't be dropped on one due another day", !model.dropTask(later.dragKey, onto: tasks[0], in: shown)
              && later.due == day.adding(days: 1))
        for task in tasks + [later] { model.context.delete(task) }
        model.save()
    }

    /// S-059 What-if changes are kept in settings, leave the real entries alone, and move the comparison.
    static func runScenario(_ model: AppModel) {
        let saved = model.scenarioChanges
        defer { model.scenarioChanges = saved }
        model.scenarioChanges = []
        guard let salary = model.scenarioEntries.first(where: { $0.kind == .income }) else {
            check("S-059 the seed has a repeating income", false)
            return
        }
        let before = (salary.amount, salary.endDate, model.fetch(Entry.self).count)
        let next = Day.today.monthStart.adding(months: 1)
        model.addScenarioChange(ScenarioChange(kind: .stop, from: next, entryKey: salary.uuid.uuidString))
        model.addScenarioChange(ScenarioChange(kind: .addOnce, from: next, amount: 0))
        check("S-059 only complete changes are added", model.scenarioChanges.count == 1)
        check("S-059 the changes are saved with the household", !model.settings.scenario.isEmpty)
        check("S-059 the real entries stay as they are",
              (salary.amount, salary.endDate, model.fetch(Entry.self).count) == before)
        let ledger = model.ledger()
        let inAYear = Day.today.adding(months: 12)
        let now = ledger.summary.projectedCash(on: inAYear) ?? 0
        let then = ledger.summary(with: model.scenarioChanges).projectedCash(on: inAYear) ?? 0
        check("S-059 stopping an income lowers the cash in a year", then < now)
        model.clearScenario()
        check("S-059 Clear All empties the changes", model.scenarioChanges.isEmpty)
        model.notice?.undo?()
        check("S-059 Undo brings them back", model.scenarioChanges.count == 1)
    }

    /// S-060 With the local AI on, a paper fills in its form, a payslip suggests its entry and a pension letter its figures.
    /// A canned model stands in for Ollama.
    static func runLocalAI(_ model: AppModel) async {
        let wasOn = model.settings.aiOn
        model.aiOverride = CannedAI(reply: CannedAI.dentist)
        model.settings.aiOn = true
        defer {
            model.settings.aiOn = wasOn
            model.aiOverride = nil
            model.closeForms()
        }
        let file = FileManager.default.temporaryDirectory.appending(path: "Scan \(UUID().uuidString.prefix(6)).txt")
        try? Data("Selftest scan, Zahnarztpraxis Basel, Anna Meier \(UUID())".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let annika = Member(name: "Annika Selftest")
        let fund = PensionAccount(name: "Selftest pension fund", pillar: .pensionFund)
        model.context.insert(annika)
        model.context.insert(fund)
        model.save()
        defer {
            model.context.delete(annika)
            model.context.delete(fund)
            model.save()
        }
        model.newDocument(file: file)
        check("S-060 the form says the local AI is reading", model.aiReading == file)
        await model.aiTask?.value
        let draft = model.documentForm
        let anna: Member? = annika
        check("S-060 the AI fills in the paper's form", draft?.kind == .bill && draft?.sender == "Zahnarztpraxis Basel"
              && draft?.amount == 340 && draft?.hasDue == true && draft?.title == "Dental check-up")
        check("S-060 the name on the paper picks the member", draft?.member == annika.persistentModelID)
        check("S-060 reading is done", model.aiReading == nil)

        model.show(suggested: [SuggestedEntry(description: "Roche salary", amount: 7200, isIncome: true, date: .today,
                                              recurrence: .monthly, category: "Salary")],
                   title: "Payslip", member: anna, reference: "selftest")
        check("S-060 one suggested entry opens the entry form", model.entryForm?.kind == .income
              && model.entryForm?.recurrence == .monthly && model.entryForm?.amountText == Money.number(7200))
        model.closeForms()
        model.show(suggested: [SuggestedEntry(description: "Coop", amount: 84, isIncome: false, date: .today, recurrence: .oneTime, category: "Groceries"),
                               SuggestedEntry(description: "SBB", amount: 56, isIncome: false, date: .today, recurrence: .oneTime, category: "Transport")],
                   title: "Card statement", member: nil, reference: "selftest-\(UUID())")
        check("S-060 several suggested entries open the list to tick", model.statementReview?.rows.count == 2
              && model.statementReview?.rows.allSatisfy(\.isTicked) == true)
        model.statementReview = nil

        var statement = StatementDraft(account: fund)
        statement.balanceText = ""
        statement.fill(with: PensionLetter(pillar: .pensionFund, provider: "Pensionskasse", date: Day(2026, 1, 1), balance: 84250,
                                           paidIn: nil, projectedCapital: 412000, projectedPension: nil, buyIn: 15000, person: ""))
        check("S-060 a pension letter fills the statement's figures", statement.balance == 84250 && statement.buyInText == Money.number(15000)
              && statement.paidInText.isEmpty)
        check("S-060 the AI's problems are said plainly",
              AppModel.aiProblem(AIError.modelMissing("qwen2.5vl:7b")).contains("ollama pull qwen2.5vl:7b"))
    }
    /// S-061 A filed policy adds its policy and premium; a new premium ends the old one; Undo puts all back; Check Filed
    /// Papers saves policies from older papers once.
    static func runPolicyPapers(_ model: AppModel) async {
        let wasOn = model.settings.aiOn
        let annika = Member(name: "Annika Selftest")
        model.context.insert(annika)
        model.settings.aiOn = true
        model.save()
        let next = Day.today.year + 1
        func file(_ reply: String, _ name: String) async -> Document? {
            model.aiOverride = CannedAI(reply: reply)
            let url = FileManager.default.temporaryDirectory.appending(path: "\(name) \(UUID().uuidString.prefix(6)).txt")
            try? Data("Selftestkasse \(name) \(UUID())".utf8).write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            model.newDocument(file: url)
            await model.aiTask?.value
            return model.saveDocumentForm()
        }
        func policy() -> InsurancePolicy? { model.policies.first { $0.insurer == "Selftestkasse Versicherungen AG" } }

        let first = await file(CannedAI.policy(premium: "380.50", year: next), "Police")
        let added = policy()
        check("S-061 a filed policy is added under Insurance", added?.kind == .healthBasic && added?.member == annika
              && added?.termEnd == Day(next, 12, 31) && added?.paper == first && model.sidebar == .insurance)
        check("S-061 its premium is a repeating expense from the new term", added?.premiumEntry?.amount == Decimal(string: "380.5")
              && added?.premiumEntry?.recurrence == .monthly && added?.premiumEntry?.date == Day(next, 1, 1)
              && added?.premiumEntry?.category == "Health insurance")
        check("S-061 the paper is listed with the insurance papers", first?.section == .insurance || first?.isInsurancePaper == true)

        let oldEntry = added?.premiumEntry
        // One action per Undo, as when people file papers one at a time.
        model.undoManager?.removeAllActions()
        // A premium letter for the year after: the old premium stops the day before the new one.
        _ = await file(CannedAI.policy(premium: "412.30", year: next + 1), "Praemie")
        let updated = policy()
        check("S-061 a premium letter updates the same policy", model.policies.filter { $0.insurer == "Selftestkasse Versicherungen AG" }.count == 1
              && updated?.premium == Decimal(string: "412.3"))
        check("S-061 the old premium ends the day before the new one", oldEntry?.endDate == Day(next, 12, 31)
              && updated?.premiumEntry?.date == Day(next + 1, 1, 1) && updated?.premiumEntry !== oldEntry)
        model.notice?.undo?()
        check("S-061 Undo puts the old premium back", policy()?.premium == Decimal(string: "380.5") && oldEntry?.endDate == nil
              && policy()?.premiumEntry === oldEntry)
        model.undoManager?.removeAllActions()
        let stillThere = policy()
        if let stillThere {
            if let entry = stillThere.premiumEntry { model.context.delete(entry) }
            model.context.delete(stillThere)
        }

        // Without the AI, a paper filed as a policy is saved by Check Filed Papers, once.
        model.settings.aiOn = false
        model.aiOverride = nil
        let paper = Document(title: "Selftest Mobiliar policy", kind: .policy, date: Day(Day.today.year, 3, 1))
        paper.sender = "Selftest Mobiliar"
        let paperFile = FileManager.default.temporaryDirectory.appending(path: "Selftest Mobiliar \(UUID().uuidString.prefix(6)).txt")
        try? Data("Selftest Mobiliar policy \(UUID())".utf8).write(to: paperFile)
        paper.path = (try? model.filer.add(paperFile, kind: .policy, title: paper.title, date: paper.date, person: nil)) ?? ""
        try? FileManager.default.removeItem(at: paperFile)
        model.context.insert(paper)
        model.save()
        check("S-061 an unlinked policy paper is waiting to be checked", model.papersToCheck.contains(paper))
        model.undoManager?.removeAllActions()
        model.checkFiledPapers()
        await model.paperCheckTask?.value
        let mobiliar = model.policies.first { $0.insurer == "Selftest Mobiliar" }
        check("S-061 Check Filed Papers saves its policy", mobiliar?.paper == paper && model.settings.checkedPapers.contains(paper.uuid.uuidString))
        check("S-061 a checked paper isn't read again", !model.papersToCheck.contains(paper))
        model.notice?.undo?()
        check("S-061 Undo removes the policy and lets the paper be checked again", !model.policies.contains { $0.insurer == "Selftest Mobiliar" }
              && model.papersToCheck.contains(paper))

        for document in model.fetch(Document.self) where document.member == annika || document == paper { model.context.delete(document) }
        // As the app's own delete does: a selection must never name a deleted document.
        model.documentSelection = []
        model.context.delete(annika)
        model.settings.aiOn = wasOn
        model.save()
    }
}

/// Prices like Yahoo and CoinGecko would give, offline: SELF.SW at 100 USD (0.90 francs each), bitcoin at 50'000.
private struct SelfTestPrices: PriceFeed {
    func share(_ symbol: String) async throws -> Quote? {
        symbol == "SELF.SW" ? Quote(price: 100, currency: "USD", at: .now) : nil
    }

    func crypto(_ ids: [String]) async throws -> [String: Quote] {
        ids.contains("bitcoin") ? ["bitcoin": Quote(price: 50_000, currency: "CHF", at: .now)] : [:]
    }

    func toCHF(_ currency: String) async throws -> Decimal? { currency == "USD" ? Decimal(string: "0.9") : 1 }
}

/// Answers like the model would, without Ollama.
private struct CannedAI: AIModel {
    let reply: String

    static let dentist = #"{"type":"bill","title":"Dental check-up","sender":"Zahnarztpraxis Basel","date":"2026-11-24","amount":340,"due_date":"2026-12-24","person":"Frau Annika Selftest"}"#

    /// A basic health insurance policy for a year, monthly premium.
    static func policy(premium: String, year: Int) -> String {
        #"{"type":"policy","title":"Health insurance \#(year)","sender":"Selftestkasse Versicherungen AG","date":"\#(year - 1)-10-01","amount":0,"due_date":"","record":"insurance","record_kind":"health_basic","reference":"77.123.456","cost":\#(premium),"frequency":"monthly","end_date":"\#(year)-12-31","notice_months":1,"item":"","person":"Annika Selftest"}"#
    }

    func answer(instructions: String, document: AIDocument, request: String, schema: [String: JSONValue]) async throws -> String { reply }
}
