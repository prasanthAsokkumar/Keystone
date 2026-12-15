import Foundation
import SwiftData
import KeystoneKit

/// S-068: the inbox from scan to Approve and back.
extension SelfTest {
    /// Answers by what the paper says: first what it is, then what it asks.
    private struct MailAI: AIModel {
        var answers: [(word: String, details: String, ask: String)]
        func answer(instructions: String, document: AIDocument, request: String, schema: [String: JSONValue]) async throws -> String {
            guard let found = answers.first(where: { document.text.contains($0.word) }) else { throw AIError.unreadableAnswer }
            if case .object(let fields)? = schema["properties"], fields["verdict"] != nil { return found.ask }
            return found.details
        }
    }

    /// Also the files too new to be offered.
    private static func emptyInbox(_ model: AppModel) {
        for old in Inbox.ready(in: model.inboxFolder, now: .distantFuture) { try? FileManager.default.removeItem(at: old) }
    }

    static func inbox(_ model: AppModel, today: Day) async {
        func turn() async { try? await Task.sleep(for: .seconds(0.1)) }
        let later = Date.now.addingTimeInterval(60), wasOn = model.settings.aiOn
        let end = today.adding(months: 5), due = today.adding(days: 20), sent = today.adding(days: -12), day = today.adding(days: -2)
        func german(_ day: Day) -> String { Letters.date(day, in: .german) }
        defer {
            model.settings.aiOn = wasOn
            model.aiOverride = nil
            model.closeForms()
            model.notice = nil
        }
        emptyInbox(model)

        // A cancelled contract waiting for its confirmation.
        let gym = Contract(provider: "Selftest Fitness", kind: .gym)
        gym.cost = 80
        gym.termEnd = end
        model.context.insert(gym)
        model.syncCost(of: gym, add: true, from: today.adding(months: -3))
        let handled = HandledCase(kind: .cancelContract)
        handled.recipient = "Selftest Fitness"
        handled.reference = "SF-20331"
        handled.contract = gym
        handled.date = end
        handled.sentOn = sent
        handled.followUpOn = sent.adding(days: 21)
        handled.createdAt = Date.now.addingTimeInterval(-86_400 * 12)
        model.context.insert(handled)
        model.save()

        func details(_ type: String, _ title: String, _ sender: String, amount: String = "0", due: Day? = nil, extra: String = #""record":"none""#) -> String {
            #"{"type":"\#(type)","title":"\#(title)","sender":"\#(sender)","date":"\#(day.iso)","amount":\#(amount),"due_date":"\#(due?.iso ?? "")","person":"",\#(extra)}"#
        }
        let none = #"{"task":"","task_due":"","matter":0,"verdict":"unclear","end_date":""}"#
        model.settings.aiOn = true
        model.aiOverride = MailAI(answers: [
            ("Selbsttestrechnung", details("bill", "Selftest bill", "Selftest Praxis", amount: "148.60", due: due), none),
            ("Kündigung", details("letter", "Selftest confirmation", "Selftest Fitness"),
             #"{"task":"Confirm it","task_due":"\#(today.iso)","matter":1,"verdict":"confirmed","end_date":"\#(end.iso)"}"#),
            ("Anmeldetalon", details("letter", "Selftest camp", "Selftest Schule"),
             #"{"task":"Return the form","task_due":"\#(due.iso)","matter":0,"verdict":"unclear","end_date":""}"#),
            ("Verlesen", details("bill", "Selftest misread", "Selftest Garage", amount: "980"), none),
            ("Handyvertrag", details("contract", "Selftest mobile", "Selftest Telecom",
             extra: #""record":"contract","record_kind":"mobile","cost":29.5,"frequency":"monthly","end_date":"\#(end.iso)","notice_months":2,"reference":"""#), none),
        ])
        func scan(_ name: String, _ text: String) {
            try? FileManager.default.createDirectory(at: model.inboxFolder, withIntermediateDirectories: true)
            SeedData.pdf(text, to: model.inboxFolder.appending(path: "\(name).pdf"))
        }
        func item(_ title: String) -> MailItem? { model.mail.first { $0.draft.title == title } }
        func documents(_ title: String) -> [Document] { model.fetch(Document.self).filter { $0.title == title } }
        scan("Selftest 1", "Selbsttestrechnung\nSelftest Praxis\nTotal CHF 148.60\nZahlbar bis \(german(due))")
        scan("Selftest 2", "Selftest Fitness\nMitglied SF-20331\nGerne bestätigen wir Ihre Kündigung per \(german(end)).")
        scan("Selftest 3", "Selftest Schule\nBitte den Anmeldetalon bis \(german(due)) zurücksenden.")
        scan("Selftest 4", "Verlesen\nSelftest Garage\nTotal CHF 890.00")
        scan("Selftest 5", "Handyvertrag\nSelftest Telecom\nCHF 29.50 pro Monat, Laufzeit bis \(german(end))")
        model.checkInbox(now: later)
        check("S-068 new scans show as being read", model.mail.count == 5 && model.mail.allSatisfy(\.isReading))
        await model.mailTask?.value
        check("S-068 every scan is read", !model.mail.contains(where: \.isReading))
        check("S-068 a bill whose figures are on it is ready", item("Selftest bill")?.isReady == true)
        check("S-068 an amount the paper doesn't show needs a look", item("Selftest misread")?.doubts == [.notInPaper(.amount)])
        check("S-068 a letter's task is prepared with its date", item("Selftest camp")?.task == "Return the form" && item("Selftest camp")?.taskDue == due)
        let answer = item("Selftest confirmation")
        check("S-068 a confirmation finds its case, without an invented task", answer?.matter == handled.uuid && answer?.verdict == .confirmed
              && answer?.end.map { Day($0) } == end && answer?.task == "" && answer?.isReady == true)
        check("S-068 nothing is done before Approve", documents("Selftest bill").isEmpty && handled.isOpen)

        let ended = gym.costEntry
        await turn()
        model.undoManager?.removeAllActions()
        let approved = model.approve(model.readyMail)
        await turn()
        check("S-068 Approve All files the ready papers and leaves the doubtful one", approved.count == 4
              && model.mail.map(\.draft.title) == ["Selftest misread"] && model.inboxFiles.count == 1)
        check("S-068 the bill is to pay", documents("Selftest bill").first?.isOpenBill == true && documents("Selftest bill").first?.expense == nil)
        check("S-068 the task is added", model.fetch(TaskItem.self).contains { $0.title == "Return the form" && $0.due == due })
        check("S-068 the contract is added", model.contracts.contains { $0.provider == "Selftest Telecom" && $0.cost == Decimal(string: "29.5") && $0.termEnd == end })
        check("S-068 the confirmation settles the case and ends the contract", handled.outcome == .accepted
              && handled.answer === documents("Selftest confirmation").first && !gym.renews && ended?.endDate == end)
        check("S-068 only the waiting paper’s reading is kept", model.settings.mailReadings.flatMap { try? JSONDecoder().decode([String: MailReading].self, from: $0) }?.count == 1)

        model.notice?.undo?()
        await turn()
        model.checkInbox(now: later)
        check("S-068 one Undo takes everything back", handled.isOpen && handled.answer == nil && gym.renews && ended?.endDate == nil
              && documents("Selftest bill").isEmpty && !model.fetch(TaskItem.self).contains { $0.title == "Return the form" }
              && !model.contracts.contains { $0.provider == "Selftest Telecom" })
        check("S-068 the scans are back, read already", model.mail.count == 5 && !model.mail.contains(where: \.isReading)
              && item("Selftest confirmation")?.matter == handled.uuid)

        // They say no: the letter joins the case, which stays open.
        if var no = item("Selftest confirmation") {
            no.verdict = .refused
            model.approve([no])
            await turn()
            check("S-068 a refusal keeps the case open with their letter", handled.isOpen && handled.answer != nil
                  && handled.stage(today: today) == .followUp && gym.renews)
            check("S-068 a refusal isn't called unanswered", !model.needsAttention().contains { $0.title.contains("No answer from Selftest Fitness") })
        }
        // Corrected in the form, the paper is filed as corrected and leaves the inbox.
        if let misread = item("Selftest misread") {
            model.edit(misread)
            model.documentForm?.amountText = "890"
            let fixed = model.saveDocumentForm()
            await turn()
            check("S-068 saving the form approves the paper", fixed?.amount == 890 && item("Selftest misread") == nil && model.documentForm == nil)
        }
        if let camp = item("Selftest camp") {
            // Without clicks in between, AppKit keeps one undo group open: start anew, so Undo takes back only this.
            model.undoManager?.removeAllActions()
            model.throwAway(camp)
            await turn()
            check("S-068 Delete moves the scan to Deleted", item("Selftest camp") == nil && !FileManager.default.fileExists(atPath: camp.file.path))
            model.notice?.undo?()
            await turn()
            check("S-068 Undo brings the scan back", FileManager.default.fileExists(atPath: camp.file.path))
        }

        // Without the AI a known company and its case are still recognised, and the words decide.
        emptyInbox(model)
        model.checkInbox(now: later)
        model.settings.aiOn = false
        handled.answer = nil
        scan("Selftest 6", "Selftest Fitness\nWir können Ihre Kündigung nicht akzeptieren.")
        model.checkInbox(now: later)
        await model.mailTask?.value
        check("S-068 without the AI a known company's answer is recognised", model.mail.first?.matter == handled.uuid && model.mail.first?.verdict == .refused)

        emptyInbox(model)
        model.checkInbox(now: later)
        model.undoManager?.removeAllActions()
        for title in ["Selftest bill", "Selftest confirmation", "Selftest misread"] { documents(title).forEach(model.context.delete) }
        if let entry = gym.costEntry { model.context.delete(entry) }
        model.context.delete(handled)
        model.context.delete(gym)
        model.save()
    }
}
