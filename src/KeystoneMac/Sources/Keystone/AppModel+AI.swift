import AppKit
import Foundation
import KeystoneKit
import SwiftData

/// The local AI (S-060): papers are read by a model in Ollama on this Mac, never sent anywhere else.
extension AppModel {
    /// The model to ask, or nil while the AI is off.
    var ai: (any AIModel)? {
        guard settings.aiOn else { return nil }
        if let aiOverride { return aiOverride }
        guard let endpoint = URL(string: settings.aiEndpoint) else { return nil }
        return Ollama(endpoint: endpoint, model: settings.aiModel)
    }

    private var householdNames: [String] { members.map(\.name) }

    /// Reads a paper being filed and fills in the form's fields the user hasn't changed in the meantime. A QR-bill's
    /// amount, payee and due date win, as they are read from the bill itself.
    func readWithAI(_ file: URL) {
        guard let ai else { return }
        aiReading = file
        let today = Day.today, names = householdNames
        aiTask = Task {
            defer { if aiReading == file { aiReading = nil } }
            let document = await Task.detached { AIDocument.read(file) }.value
            guard documentForm?.file == file, let before = documentForm else { return }
            do {
                let details = try await PaperAI.describe(document, with: ai, today: today, household: names)
                guard var draft = documentForm, draft.file == file else { return }
                draft.fill(with: details, before: before, member: People.match(details.person, members: names).map { members[$0].persistentModelID })
                documentForm = draft
            } catch {
                notice = Notice(text: Self.aiProblem(error))
            }
        }
    }

    /// Payslips, bills and statements suggest their entries: one opens the entry form, several the list to tick.
    func suggestEntries(from document: Document) {
        guard let ai else { return }
        guard !document.path.isEmpty, filer.exists(document.path) else {
            notice = Notice(text: String(localized: "The file of “\(document.title)” is no longer in the documents folder."))
            return
        }
        let file = filer.url(document.path), today = Day.today, title = document.title, member = document.member
        let reference = "ai-\(document.uuid.uuidString)"
        notice = Notice(text: String(localized: "Reading “\(title)” with the local AI…"))
        aiTask = Task {
            let paper = await Task.detached { AIDocument.read(file) }.value
            do {
                let entries = try await PaperAI.entries(paper, with: ai, today: today)
                notice = nil
                show(suggested: entries, title: title, member: member, reference: reference)
            } catch {
                notice = Notice(text: Self.aiProblem(error))
            }
        }
    }

    func show(suggested entries: [SuggestedEntry], title: String, member: Member?, reference: String) {
        switch entries.count {
        case 0:
            notice = Notice(text: String(localized: "The local AI found no income or expenses in “\(title)”."))
        case 1:
            let entry = entries[0]
            newEntry(kind: entry.isIncome ? .income : .expense)
            entryForm?.summary = entry.description
            entryForm?.amountText = Money.number(entry.amount)
            entryForm?.recurrence = entry.recurrence
            entryForm?.date = entry.date.date()
            entryForm?.category = Categories.display(entry.category)
            entryForm?.member = member?.persistentModelID
        default:
            let earlier = fetch(Entry.self).map { EarlierEntry(text: $0.summary, category: $0.category, isIncome: $0.kind == .income,
                                                               date: $0.date, bankReference: $0.bankReference) }
            // Each suggestion gets its own reference, so suggesting again never adds a booking twice.
            let lines = entries.enumerated().map { index, entry in
                BankLine(date: entry.date, amount: entry.isIncome ? entry.amount : -entry.amount, text: entry.description,
                         reference: "\(reference)-\(index)")
            }
            var rows = StatementImport.rows(BankStatement(lines: lines), earlier: earlier, ownIbans: [])
            for index in rows.indices { rows[index].category = Categories.display(entries[index].category) }
            statementReview = StatementReview(fileName: title, rows: rows, account: accounts.first?.persistentModelID, closingBalance: nil)
        }
    }

    /// Fills the pension statement form from the letter's figures.
    func readPensionLetter(_ file: URL) {
        guard let ai else { return }
        let names = householdNames
        aiReading = file
        aiTask = Task {
            defer { aiReading = nil }
            let access = file.startAccessingSecurityScopedResource()
            let paper = await Task.detached { AIDocument.read(file) }.value
            if access { file.stopAccessingSecurityScopedResource() }
            do {
                let letter = try await PaperAI.pension(paper, with: ai, household: names)
                guard var draft = statementForm else { return }
                draft.fill(with: letter)
                statementForm = draft
            } catch {
                notice = Notice(text: Self.aiProblem(error))
            }
        }
    }

    /// The models installed in Ollama, for Settings; throws when Ollama can't be reached.
    func installedModels() async throws -> [String] {
        guard let endpoint = URL(string: settings.aiEndpoint) else { throw AIError.unreachable(endpoint: settings.aiEndpoint) }
        return try await Ollama(endpoint: endpoint, model: settings.aiModel).models()
    }

    static func aiProblem(_ error: Error) -> String {
        switch error as? AIError {
        case .unreachable(let endpoint)?:
            String(localized: "Can’t reach Ollama at \(endpoint). Open the Ollama app, or turn the local AI off in Settings.")
        case .modelMissing(let model)?: String(localized: "The model “\(model)” isn’t installed. In Terminal, run: ollama pull \(model)")
        case .tooSlow?: String(localized: "The local AI took too long to answer. Fill in the form by hand, or try a shorter paper.")
        case .unreadableAnswer?: String(localized: "The local AI’s answer couldn’t be read. Fill in the form by hand, or try again.")
        case .server(let message)?: String(localized: "Ollama couldn’t read the paper: \(message)")
        case nil: String(localized: "The local AI couldn’t read the paper: \(error.localizedDescription)")
        }
    }
}

extension DocumentDraft {
    /// Takes the AI's suggestions for fields still as they were when it started reading; a QR-bill's figures stay.
    mutating func fill(with details: PaperDetails, before: DocumentDraft, member: PersistentIdentifier?) {
        let fromQrBill = !paymentReference.isEmpty || !paymentIban.isEmpty
        if kind == before.kind, let found = details.kind, !(fromQrBill && !found.isPayable) { kind = found }
        if title == before.title, !details.title.isEmpty { title = details.title }
        if sender == before.sender, !fromQrBill, !details.sender.isEmpty { sender = details.sender }
        if date == before.date, let day = details.date { date = day.date() }
        if amountText == before.amountText, !fromQrBill, let amount = details.amount, kind.isPayable { amountText = Money.number(amount) }
        if hasDue == before.hasDue, dueDate == before.dueDate, !fromQrBill, let due = details.dueDate, kind.isPayable {
            hasDue = true
            dueDate = due.date()
        }
        if self.member == nil, before.member == nil, let member { self.member = member }
        record = details.record
    }
}

extension StatementDraft {
    /// The letter's figures; a figure it doesn't show leaves the field as it is.
    mutating func fill(with letter: PensionLetter) {
        if let day = letter.date { date = day.date() }
        if let balance = letter.balance { balanceText = Money.number(balance) }
        if let paidIn = letter.paidIn { paidInText = Money.number(paidIn) }
        if let capital = letter.projectedCapital { capitalText = Money.number(capital) }
        if let pension = letter.projectedPension { pensionText = Money.number(pension) }
        if let buyIn = letter.buyIn { buyInText = Money.number(buyIn) }
    }
}
