import Foundation
import SwiftData
import KeystoneKit

/// The inbox reads itself (S-068): every scan is read in the background and prepared, and Approve does it all.
extension AppModel {
    var readyMail: [MailItem] { mail.filter(\.isReady) }
    func mailItem(_ file: URL) -> MailItem? { mail.first { $0.file == file } }

    /// "2 ready to approve · 1 needs a look", for the Overview.
    var inboxDetail: String {
        let ready = readyMail.count, reading = mail.filter(\.isReading).count, look = mail.count - ready - reading
        var parts: [String] = []
        if ready > 0 { parts.append(String(localized: "\(ready) ready to approve")) }
        if look > 0 { parts.append(String(localized: "\(look) to check")) }
        if reading > 0 { parts.append(String(localized: "\(reading) being read")) }
        return parts.joined(separator: " · ")
    }

    // MARK: Reading

    /// Reads the scans that aren't prepared yet, one at a time. Called with every look into the inbox.
    func readInbox() {
        if mail.contains(where: { !inboxFiles.contains($0.file) }) { mail.removeAll { !inboxFiles.contains($0.file) } }
        let new = inboxFiles.filter { mailItem($0) == nil }
        if !new.isEmpty {
            let known = readings
            for file in new {
                var item = MailItem(file: file)
                if let reading = known[item.hash] { prepare(&item, from: reading) }
                mail.append(item)
            }
        }
        guard mailTask == nil, mail.contains(where: \.isReading) else { return }
        mailTask = Task {
            while let next = mail.first(where: \.isReading) { await read(next) }
            mailTask = nil
        }
    }

    /// Asks again after the AI was turned on or Ollama started.
    func readAgain(_ item: MailItem) {
        guard let index = mail.firstIndex(where: { $0.id == item.id }) else { return }
        mail[index] = MailItem(file: item.file)
        keep(nil, for: item.hash)
        readInbox()
    }

    private func read(_ item: MailItem) async {
        let file = item.file
        let bill = await QrBillScanner.read(file)
        let text = await Task.detached(priority: .utility) { DocumentText.read(file) }.value
        var reading = MailReading(text: text, bill: bill), problem: String?
        if let ai {
            do {
                let paper = await Task.detached(priority: .utility) { AIDocument.read(file) }.value
                let today = Day.today
                let details = try await PaperAI.describe(paper, with: ai, today: today, household: members.map(\.name))
                let matters = MailRules.matters(sender: details.sender, text: text, date: details.date, open: openMatters)
                // Bills and payslips ask for nothing but money, unless they may answer a case.
                let mayAsk = ![.bill, .invoice, .payslip].contains(details.kind ?? .other)
                if mayAsk || !matters.isEmpty {
                    let german = Bundle.main.preferredLocalizations.first?.hasPrefix("de") == true
                    reading.ask = try await PaperAI.ask(paper, with: ai, today: today, language: german ? "German" : "English", matters: matters)
                }
                reading.details = details
            } catch {
                problem = Self.aiProblem(error)
            }
        }
        // Gone meanwhile: filed by hand, deleted, or the inbox moved.
        guard let index = mail.firstIndex(where: { $0.id == item.id && $0.hash == item.hash }) else { return }
        prepare(&mail[index], from: reading)
        mail[index].problem = problem
        if problem == nil { keep(reading, for: item.hash) }
    }

    /// What was read before, by file hash; only for scans still in the inbox.
    private var readings: [String: MailReading] {
        settings.mailReadings.flatMap { try? JSONDecoder().decode([String: MailReading].self, from: $0) } ?? [:]
    }

    func keep(_ reading: MailReading?, for hash: String) {
        guard !hash.isEmpty else { return }
        var all = readings
        guard all[hash] != reading else { return }
        all[hash] = reading
        settings.mailReadings = all.isEmpty ? nil : try? JSONEncoder().encode(all)
        save()
    }

    // MARK: Preparing

    /// The cases whose letter is out, as the rules and the model see them.
    var openMatters: [OpenMatter] {
        handledCases.compactMap { handled in
            guard handled.isOpen, handled.answer == nil, let sent = handled.firstSentOn ?? handled.sentOn else { return nil }
            return OpenMatter(id: handled.uuid, recipient: handled.recipient, reference: handled.reference,
                              about: "\(handled.kind.englishName): \(handled.subject)", sentOn: sent)
        }
    }

    /// Turns what was read into how the paper is filed and what else approving does.
    func prepare(_ item: inout MailItem, from reading: MailReading) {
        item.isReading = false
        item.reading = reading
        var draft = DocumentDraft(file: item.file)
        if let bill = reading.bill { draft.apply(bill) }
        let names = members.map(\.name), head = String(reading.text.prefix(800))
        func member(_ written: String) -> PersistentIdentifier? { People.match(written, members: names).map { members[$0].persistentModelID } }
        if let details = reading.details {
            draft.fill(with: details, before: draft, member: member(details.person))
            draft.record = nil
        } else {
            draft.member = member(head)
            let known = policies.map(\.insurer) + contracts.map(\.provider) + handledCases.map(\.recipient) + fetch(Document.self).map(\.sender)
            if draft.sender.isEmpty { draft.sender = MailRules.knownSender(in: reading.text, known: known) ?? "" }
        }
        // A scanner's "Scan 2026-12-15 0812" says nothing; who it is from does.
        if reading.details?.title.isEmpty ?? true, !draft.sender.isEmpty { draft.title = "\(String(localized: draft.kind.title)) \(draft.sender)" }
        item.draft = draft

        let filed = fetch(Document.self)
        let facts = filed.map { PaperFacts(hash: $0.fileHash, reference: $0.paymentReference, sender: $0.sender, amount: $0.amount, date: $0.date) }
        let twin = DuplicateFinder.find(PaperFacts(reference: draft.paymentReference, sender: draft.sender, amount: draft.amount, date: Day(draft.date)), in: facts)
        item.paperDoubts = MailRules.doubts(reading, kind: draft.kind, amount: draft.amount, dueDate: draft.hasDue ? Day(draft.dueDate) : nil,
                                            duplicate: twin.map { filed[$0.index].title })
        prepareAnswer(&item)
        prepareRecord(&item)
        // A bill asks for money only; a task from one is the model's invention.
        if !draft.kind.isPayable, let task = MailRules.task(reading.ask, text: reading.text) {
            item.task = task.title
            item.taskDue = task.due
            if let due = task.due, !MailRules.shows(due, in: reading.text) { item.paperDoubts.append(.notInPaper(.taskDate)) }
        }
    }

    private func prepareRecord(_ item: inout MailItem) {
        let draft = item.draft
        guard let record = MailRules.record(item.reading.details, answersCase: item.matter != nil) else { return }
        if record.kind == .insurance {
            item.policy = record
        } else {
            let found = recordDraft(record, name: draft.sender.isEmpty ? draft.title : draft.sender, title: draft.title,
                                    member: member(draft.member), date: Day(draft.date), amount: draft.amount, receipt: nil)
            guard let found, found.isValid else { return }
            item.record = found
        }
        func doubt(_ field: MailDoubt.Field) {
            if !item.paperDoubts.contains(.notInPaper(field)) { item.paperDoubts.append(.notInPaper(field)) }
        }
        if let cost = record.cost, !MailRules.shows(cost, in: item.reading.text) { doubt(.amount) }
        if let end = record.endDate, !MailRules.shows(end, in: item.reading.text) { doubt(.endDate) }
    }

    private func prepareAnswer(_ item: inout MailItem) {
        let reading = item.reading
        let found = MailRules.matters(sender: item.draft.sender, text: reading.text, date: Day(item.draft.date), open: openMatters)
        let chosen: OpenMatter?
        if let ask = reading.ask {
            chosen = found.first { $0.id == ask.matter }
        } else {
            // Without the AI a bill from them is just a bill.
            chosen = item.draft.kind.isPayable ? nil : found.first
            if chosen != nil, found.count > 1 { item.paperDoubts.append(.severalCases) }
        }
        guard let chosen, let handled = handledCase(uuid: chosen.id) else { return }
        item.matter = chosen.id
        item.verdict = MailRules.verdict(ai: reading.ask?.verdict, text: reading.text)
        // The case's own row says it all; "couldn't tell what this is" doesn't fit any more.
        item.paperDoubts.removeAll { $0 == .notRead }
        guard handled.kind.isCancellation else { return }
        let shown = [reading.ask?.endDate, handled.date].compactMap { $0 }.first { MailRules.shows($0, in: reading.text) }
        item.end = (shown ?? reading.ask?.endDate ?? handled.date ?? .today).date()
        item.endIsGuess = shown == nil
    }

    // MARK: Approving

    /// Files the papers and does everything ticked for them. One Undo takes all of it back, the scans included.
    @discardableResult
    func approve(_ items: [MailItem], today: Day = .today) -> [Document] {
        var filed: [Document] = [], undo: [(AppModel) -> Void] = []
        for item in items {
            // Scanned anew under the same name: what was prepared belongs to the other paper.
            guard DocumentFiler.hash(of: item.file) == item.hash else { readAgain(item); continue }
            let document: Document
            do { document = try store(item.draft) } catch {
                notice = Notice(text: Self.filingProblem(item.draft, error))
                continue
            }
            filed.append(document)
            let id = document.persistentModelID, scan = item.file, reading = item.reading, hash = item.hash
            undo.append { model in
                guard let document = model.document(id) else { return }
                try? FileManager.default.createDirectory(at: model.inboxFolder, withIntermediateDirectories: true)
                try? FileManager.default.moveItem(at: model.filer.url(document.path), to: scan)
                if let expense = document.expense { model.context.delete(expense) }
                model.context.delete(document)
                if item.reading.details != nil || item.reading.bill != nil { model.keep(reading, for: hash) }
            }
            undo += carryOut(item, with: document, today: today)
            keep(nil, for: hash)
        }
        guard !filed.isEmpty else { return [] }
        save()
        readTexts()
        let text = filed.count == 1 ? String(localized: "Approved “\(filed[0].title)”") : String(localized: "Approved \(filed.count) papers")
        registerUndo(String(localized: "Approve"), notice: text) { model in
            undo.reversed().forEach { $0(model) }
            model.save()
            model.checkInbox()
            model.notice = nil
        }
        return filed
    }

    /// The ticked steps besides filing. Returns how to undo them; settling a case registers its own undo, which runs
    /// with this one, as both are made in the same turn.
    private func carryOut(_ item: MailItem, with document: Document, today: Day) -> [(AppModel) -> Void] {
        var undo: [(AppModel) -> Void] = []
        if item.keepsRecord {
            if let policy = item.policy { undo.append(savePolicy(from: document, record: policy, today: today).undo) }
            if var record = item.record {
                if case .warranty(var draft) = record { draft.receipt = document.persistentModelID; record = .warranty(draft) }
                undo.append(saveRecord(record))
            }
        }
        let title = item.task.trimmingCharacters(in: .whitespaces)
        if item.addsTask, !title.isEmpty {
            let task = TaskItem(title: title, due: item.taskDue)
            task.member = document.member
            task.notes = document.sender.isEmpty ? document.title : "\(document.sender): \(document.title)"
            context.insert(task)
            save()
            let id = task.persistentModelID
            undo.append { model in if let task = model.task(id) { model.context.delete(task) } }
        }
        if item.answersCase, let uuid = item.matter, let handled = handledCase(uuid: uuid), handled.isOpen {
            handled.answer = document
            if item.verdict == .confirmed {
                settle(handled, end: item.end.map { Day($0) }, on: today)
            } else {
                // Answered, but not as asked: the case is the user's move now.
                let before = handled.followUpOn
                handled.followUpOn = today
                undo.append { model in model.handledCase(uuid: uuid)?.followUpOn = before }
            }
        }
        return undo
    }

    /// Adverts and other papers nobody needs: the scan goes to the Deleted folder.
    func throwAway(_ item: MailItem) {
        guard let path = Inbox.discard(item.file, filer: filer) else { return }
        let name = item.file.lastPathComponent
        checkInbox()
        registerUndo(String(localized: "Delete Scan"), notice: String(localized: "Deleted “\(name)”. The file is in the Deleted folder.")) { model in
            _ = try? model.filer.restore(path, to: "\(Inbox.folderName)/\(name)")
            model.checkInbox()
            model.notice = nil
        }
    }

    /// The document form with what was read; saving it there approves the paper with its other steps.
    func edit(_ item: MailItem) {
        closeForms()
        documentForm = item.draft
    }
}

extension CaseKind {
    /// For the model's question, which is in English.
    var englishName: String {
        switch self {
        case .cancelPolicy, .cancelContract: "Cancellation"
        case .disputeBill: "Objection to a bill"
        case .instalments: "Request to pay in instalments"
        case .warrantyClaim: "Warranty claim"
        case .refund: "Request for money back"
        case .taxExtension: "Request for more time for the tax return"
        }
    }
}
