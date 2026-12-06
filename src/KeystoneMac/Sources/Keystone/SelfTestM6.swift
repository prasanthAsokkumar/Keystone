import Foundation
import SwiftData
import KeystoneKit

/// M6's checks, one block per story, after M5's.
extension SelfTest {
    static func runM6(_ model: AppModel) async {
        runDocumentsFolder(model)
        runDrops(model)
        runScenario(model)
        await runLocalAI(model)
        await runPolicyPapers(model)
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
        model.context.delete(annika)
        model.settings.aiOn = wasOn
        model.save()
    }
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
