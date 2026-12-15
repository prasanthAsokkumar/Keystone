import AppKit
import Foundation
import SwiftData
import KeystoneKit

/// What the document form holds while someone types (S-011).
struct DocumentDraft: Equatable {
    var editing: PersistentIdentifier?
    /// The file to file; nil when editing (the file is already filed) or filing a paper without a scan.
    var file: URL?
    var kind: DocumentKind = .bill
    var member: PersistentIdentifier?
    var title = ""
    var sender = ""
    var date = Date.now
    var amountText = ""
    var hasDue = false
    var dueDate = Date.now.addingTimeInterval(86_400 * 30)
    var paid = false
    var paidDate = Date.now
    var notes = ""
    /// The bill becomes a one-time expense on its due date (S-012).
    var addToExpenses = false
    var category = Categories.display("Bills")
    /// From a QR-bill (S-015): where to pay and the reference to quote.
    var paymentIban = ""
    var paymentReference = ""
    /// What the local AI says the paper also is, like an insurance policy (S-061).
    var record: PaperRecord?
    /// Pay in instalments (S-013): the parts, made by Split and editable one by one.
    var inParts = false
    var partCount = 3
    var everyMonths = 1
    var parts: [PartDraft] = []
    var showErrors = false

    struct PartDraft: Equatable, Identifiable {
        var id = UUID()
        var date: Date
        var amountText: String
        var paidOn: Day?
        var amount: Decimal? { Money.parse(amountText).flatMap { $0 > 0 ? $0 : nil } }
    }

    /// Splits the amount into equal parts from the due date (or a month after the document date).
    mutating func splitParts() {
        guard let total = amount, total > 0 else { parts = []; return }
        let first = hasDue ? Day(dueDate) : Day(date).adding(months: 1)
        let paid = parts.map(\.paidOn)
        parts = InstalmentPlan.split(total: total, count: partCount, first: first, everyMonths: everyMonths).enumerated().map { index, part in
            PartDraft(date: part.dueDate.date(), amountText: Money.number(part.amount), paidOn: index < paid.count ? paid[index] : nil)
        }
    }

    var partsError: String? {
        guard inParts, kind.isPayable else { return nil }
        guard let total = amount, total > 0 else { return String(localized: "Enter the bill’s amount to pay it in parts.") }
        if parts.isEmpty { return String(localized: "Split the amount into parts.") }
        if parts.contains(where: { $0.amount == nil }) { return String(localized: "Every part needs an amount above zero.") }
        let sum = parts.reduce(Decimal(0)) { $0 + ($1.amount ?? 0) }
        return sum == total ? nil : String(localized: "The parts add up to \(Money.exact(sum)), not \(Money.exact(total)).")
    }

    var amount: Decimal? { Money.parse(amountText) }
    var titleError: String? {
        title.trimmingCharacters(in: .whitespaces).isEmpty && file == nil && editing == nil
            ? String(localized: "Give the document a title or add its file.") : nil
    }
    var amountError: String? {
        guard kind.isPayable, !amountText.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return (amount ?? 0) > 0 ? nil : String(localized: "Enter an amount above zero, or leave it empty.")
    }
    var isValid: Bool { titleError == nil && amountError == nil && partsError == nil }

    /// Fills in what a QR-bill says. Its amount, payee, IBAN and reference win over what was there.
    mutating func apply(_ bill: QrBill) {
        let reading = PaperReading(sender: sender, amount: amount, iban: paymentIban, reference: paymentReference,
                                   date: nil, dueDate: hasDue ? Day(dueDate) : nil).with(bill)
        sender = reading.sender
        if let amount = reading.amount { amountText = Money.number(amount) }
        paymentIban = reading.iban
        paymentReference = reading.reference
        if let due = reading.dueDate { hasDue = true; dueDate = due.date() }
        if let invoiced = bill.invoiceDate { date = invoiced.date() }
        if !kind.isPayable { kind = .bill }
    }

    init(file: URL? = nil) {
        self.file = file
        if let file {
            let name = file.deletingPathExtension().lastPathComponent
            let guessed = PaperGuess.title(fromName: name)
            title = guessed.isEmpty ? name : guessed
            kind = PaperGuess.kind(fromName: name)
            if let day = PaperGuess.date(fromName: name) { date = day.date() }
        }
    }

    init(document: Document) {
        editing = document.persistentModelID
        kind = document.kind
        member = document.member?.persistentModelID
        title = document.title
        sender = document.sender
        date = document.date.date()
        amountText = document.amount.map { Money.number($0) } ?? ""
        hasDue = document.dueDate != nil
        dueDate = (document.dueDate ?? document.date).date()
        paid = document.paidOn != nil
        paidDate = (document.paidOn ?? .today).date()
        notes = document.notes
        paymentIban = document.paymentIban
        paymentReference = document.paymentReference
        let partExpense = document.instalments.compactMap(\.expense).first
        addToExpenses = document.expense != nil || partExpense != nil
        category = Categories.display((document.expense ?? partExpense)?.category ?? "Bills")
        inParts = document.hasInstalments
        if inParts {
            parts = document.partsInOrder.map { PartDraft(date: $0.dueDate.date(), amountText: Money.number($0.amount), paidOn: $0.paidOn) }
            partCount = parts.count
            if parts.count > 1 {
                let first = Day(parts[0].date), second = Day(parts[1].date)
                everyMonths = max(1, (second.year - first.year) * 12 + second.month - first.month)
            }
        }
    }
}

extension AppModel {
    var documentsRoot: URL { Store.documentsRoot(setting: settings.documentsFolder) }
    var filer: DocumentFiler { DocumentFiler(root: documentsRoot) }

    func document(_ id: PersistentIdentifier?) -> Document? { live(id) }

    /// Opens the document form, with a file when one was dropped or picked.
    func newDocument(file: URL? = nil) {
        closeForms()
        var draft = DocumentDraft(file: file)
        if file == nil { draft.kind = .bill }
        documentForm = draft
        sidebar = .documents
        if let file {
            readQrBill(file)
            readWithAI(file)
        }
    }

    func edit(_ document: Document) {
        closeForms()
        documentForm = DocumentDraft(document: document)
    }

    /// Files a new document (copying its file into the folder) or saves changes (moving the file if needed).
    @discardableResult
    func saveDocumentForm() -> Document? {
        guard var draft = documentForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            documentForm = draft
            return nil
        }
        // A scan from the inbox: filing it also does what else was prepared for it (S-068).
        if let file = draft.file, var item = mailItem(file) {
            item.draft = draft
            guard let document = approve([item]).first else { return nil }
            documentForm = nil
            return document
        }
        let document: Document
        do {
            document = try store(draft)
        } catch {
            draft.showErrors = true
            documentForm = draft
            notice = Notice(text: Self.filingProblem(draft, error))
            return nil
        }
        readTexts()
        sidebar = .documents
        highlighted = document.persistentModelID
        documentSelection = [document.persistentModelID]
        documentForm = nil
        if draft.editing == nil { followUp(document, record: draft.record) }
        return document
    }

    static func filingProblem(_ draft: DocumentDraft, _ error: Error) -> String {
        let title = draft.title.trimmingCharacters(in: .whitespaces)
        return String(localized: "Keystone could not file “\(title.isEmpty ? String(localized: draft.kind.title) : title)”: \(error.localizedDescription)")
    }

    /// Files a new document (copying its file into the folder) or saves changes, with its expense and parts. Opens nothing.
    func store(_ draft: DocumentDraft) throws -> Document {
        let member = member(draft.member)
        let title = draft.title.trimmingCharacters(in: .whitespaces)
        let document = document(draft.editing) ?? Document(title: title, kind: draft.kind, date: Day(draft.date))
        document.title = title.isEmpty ? String(localized: draft.kind.title) : title
        document.kind = draft.kind
        document.sender = draft.sender.trimmingCharacters(in: .whitespaces)
        document.member = member
        document.date = Day(draft.date)
        document.amount = draft.kind.isPayable ? draft.amount.flatMap { $0 > 0 ? $0 : nil } : nil
        document.dueDate = draft.kind.isPayable && draft.hasDue ? Day(draft.dueDate) : nil
        document.paidOn = draft.kind.isPayable && draft.paid && !draft.inParts ? Day(draft.paidDate) : nil
        document.notes = draft.notes
        document.paymentIban = draft.paymentIban
        document.paymentReference = draft.paymentReference
        if draft.editing == nil { context.insert(document) }
        syncParts(of: document, draft.kind.isPayable && draft.inParts ? draft.parts : [])
        syncExpense(of: document, add: draft.addToExpenses, category: draft.category)
        do {
            if draft.editing == nil {
                if let file = draft.file {
                    document.fileHash = DocumentFiler.hash(of: file) ?? ""
                    document.path = try filer.add(file, kind: document.kind, title: document.title, date: document.date, person: member?.name)
                    removeFromInbox(file)
                }
            } else if !document.path.isEmpty {
                document.path = try filer.refile(document.path, kind: document.kind, title: document.title,
                                                 date: document.date, person: member?.name)
            }
        } catch {
            if draft.editing == nil {
                if let expense = document.expense { context.delete(expense) }
                context.delete(document)
            }
            throw error
        }
        save()
        return document
    }

    /// Deletes documents; their files move to `Deleted/`. Undo brings both back.
    func delete(_ documents: [Document]) {
        guard !documents.isEmpty else { return }
        let filer = self.filer
        let copies: [(DocumentCopy, String?)] = documents.map { document in
            (DocumentCopy(document), document.path.isEmpty ? nil : try? filer.delete(document.path))
        }
        if let editing = documentForm?.editing, documents.contains(where: { $0.persistentModelID == editing }) { documentForm = nil }
        documents.forEach(context.delete)
        documentSelection = []
        save()
        let text = documents.count == 1
            ? String(localized: "Deleted “\(documents[0].title)”. The file is in the Deleted folder.")
            : String(localized: "Deleted \(documents.count) documents. The files are in the Deleted folder.")
        registerUndo(String(localized: "Delete Document"), notice: text) { model in
            for (copy, deleted) in copies {
                let document = copy.restore(into: model.context)
                if let deleted, let back = try? model.filer.restore(deleted, to: copy.path) { document.path = back }
            }
            model.save()
            model.notice = nil
        }
    }

    /// Keeps the bill's one-time expense in step: on its due date (or its date), its amount, title and member.
    /// Turning "Add to Expenses" off removes the expense again.
    func syncExpense(of document: Document, add: Bool, category: String) {
        let category = Categories.stored(category.isEmpty ? "Bills" : category)
        let summary = document.sender.isEmpty ? document.title : "\(document.sender): \(document.title)"
        // With instalments each part has its own expense, replacing the bill's single one.
        let parts = document.partsInOrder
        for (index, part) in parts.enumerated() {
            guard add else {
                if let expense = part.expense { part.expense = nil; context.delete(expense) }
                continue
            }
            let expense = part.expense ?? {
                let created = Entry(summary: "", amount: part.amount, kind: .expense, date: part.dueDate)
                context.insert(created)
                part.expense = created
                return created
            }()
            expense.summary = String(localized: "\(summary) (\(index + 1) of \(parts.count))")
            expense.amount = part.amount
            expense.date = part.dueDate
            expense.member = document.member
            expense.category = category
        }
        guard add, parts.isEmpty, document.kind.isPayable, let amount = document.amount, amount > 0 else {
            if let expense = document.expense {
                document.expense = nil
                context.delete(expense)
            }
            return
        }
        let expense = document.expense ?? {
            let created = Entry(summary: "", amount: amount, kind: .expense, date: document.date)
            context.insert(created)
            document.expense = created
            return created
        }()
        expense.summary = summary
        expense.amount = amount
        expense.kind = .expense
        expense.recurrence = .oneTime
        expense.date = document.dueDate ?? document.date
        expense.member = document.member
        expense.category = category
    }

    /// Replaces the bill's parts with the form's. A bill in parts is paid once every part is.
    func syncParts(of document: Document, _ parts: [DocumentDraft.PartDraft]) {
        for old in document.instalments {
            if let expense = old.expense { context.delete(expense) }
            context.delete(old)
        }
        document.instalments = parts.compactMap { draft in
            guard let amount = draft.amount else { return nil }
            let part = Instalment(dueDate: Day(draft.date), amount: amount)
            part.paidOn = draft.paidOn
            context.insert(part)
            return part
        }
        if document.hasInstalments {
            document.paidOn = document.progress.isPaid ? document.partsInOrder.compactMap(\.paidOn).max() : nil
        }
    }

    /// Ticks bills off as paid today. Their expenses stay as they are. Undo unticks them.
    /// A bill in parts ticks off its next part, and is paid with its last.
    func markPaid(_ documents: [Document], on day: Day = .today) {
        let open = documents.filter { $0.kind.isPayable && !$0.isPaid }
        guard !open.isEmpty else { return }
        var ticked: [Instalment] = []
        for document in open {
            if let part = document.nextInstalment {
                part.paidOn = day
                ticked.append(part)
                if document.progress.isPaid { document.paidOn = day }
            } else {
                document.paidOn = day
            }
        }
        save()
        let ids = open.map(\.persistentModelID)
        let partIDs = ticked.map(\.persistentModelID)
        let text: String
        if open.count == 1, let part = ticked.first, let document = part.document, !document.isPaid {
            let number = (document.partsInOrder.firstIndex { $0 === part } ?? 0) + 1
            text = String(localized: "Marked part \(number) of \(document.instalments.count) of “\(document.title)” paid")
        } else {
            text = open.count == 1 ? String(localized: "Marked “\(open[0].title)” paid") : String(localized: "Marked \(open.count) bills paid")
        }
        registerUndo(String(localized: "Mark Paid"), notice: text) { model in
            ids.compactMap(model.document).forEach { $0.paidOn = nil }
            partIDs.compactMap { model.live($0) as Instalment? }.forEach { $0.paidOn = nil }
            model.save()
            model.notice = nil
        }
    }

    /// Reads the words of filed documents not read yet, one at a time in the background, so search finds them.
    func readTexts() {
        guard textReading == nil else { return }
        textReading = Task {
            while let document = fetch(Document.self).first(where: { !$0.textRead }) {
                let url = document.path.isEmpty ? nil : filer.url(document.path)
                let text = await Task.detached(priority: .utility) { url.map(DocumentText.read) ?? "" }.value
                document.text = text
                document.textRead = true
                save()
            }
            textReading = nil
        }
    }

    func open(_ document: Document) {
        guard filer.exists(document.path) else { return }
        NSWorkspace.shared.open(filer.url(document.path))
    }

    func revealInFinder(_ document: Document) {
        guard filer.exists(document.path) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([filer.url(document.path)])
    }

    func openDocumentsFolder() {
        try? FileManager.default.createDirectory(at: documentsRoot, withIntermediateDirectories: true)
        NSWorkspace.shared.open(documentsRoot)
    }

    /// Files dropped on the window or picked with Add Documents… One opens the form; several open the list (S-014).
    func receive(files: [URL]) {
        // Nothing comes in past the lock (S-051).
        guard !isLocked else { return }
        let files = files.filter { !$0.hasDirectoryPath }
        guard let first = files.first else { return }
        // On the Inbox tab, files from elsewhere join the scans and are read like them (S-068).
        if sidebar == .handleIt, tab(of: .handleIt) == .inbox, !files.contains(where: { Inbox.contains($0, root: documentsRoot) }) {
            return addToInbox(files)
        }
        if files.count == 1 {
            newDocument(file: first)
        } else {
            closeForms()
            sidebar = .documents
            let bulk = BulkImport(files: files, filed: fetch(Document.self))
            bulkImport = bulk
            readQrBills(bulk)
        }
    }

    /// Reads the file's QR-bill in the background and fills in the form, if it still shows that file.
    func readQrBill(_ file: URL) {
        qrReading = Task {
            guard let bill = await QrBillScanner.read(file), documentForm?.file == file else { return }
            documentForm?.apply(bill)
        }
    }

    /// The same for every row of the list; a bill already filed is then found by its reference too.
    func readQrBills(_ bulk: BulkImport) {
        let filed = fetch(Document.self)
        qrReading = Task {
            for row in bulk.rows {
                guard let bill = await QrBillScanner.read(row.file),
                      let index = bulkImport?.rows.firstIndex(where: { $0.id == row.id }) else { continue }
                bulkImport?.rows[index].draft.apply(bill)
                if bulkImport?.rows[index].duplicate == nil, let draft = bulkImport?.rows[index].draft {
                    bulkImport?.rows[index].markDuplicate(in: filed, reading: draft)
                }
            }
        }
    }

    /// Files every ticked row of the list. Returns how many were filed.
    @discardableResult
    func saveBulkImport() -> Int {
        guard let bulk = bulkImport else { return 0 }
        var filed: [PersistentIdentifier] = []
        var failed: [String] = []
        for row in bulk.rows where row.include {
            documentForm = row.draft
            if let document = saveDocumentForm() { filed.append(document.persistentModelID) } else { failed.append(row.file.lastPathComponent) }
        }
        documentForm = nil
        bulkImport = nil
        documentSelection = Set(filed)
        notice = Notice(text: failed.isEmpty
            ? String(localized: "Filed \(filed.count) documents")
            : String(localized: "Filed \(filed.count) documents. Keystone could not file \(failed.joined(separator: ", ")).")
        )
        return filed.count
    }

    /// "Show It": leaves the list and selects the paper already filed.
    func showFiled(_ id: PersistentIdentifier) {
        bulkImport = nil
        sidebar = .documents
        documentSelection = [id]
    }
}

/// Everything about a document, so Undo can bring a deleted one back.
private struct DocumentCopy {
    let title, sender, notes, path, fileHash, paymentIban, paymentReference: String
    let kind: DocumentKind
    let member: Member?
    let date: Day
    let amount: Decimal?
    let dueDate, paidOn: Day?
    let expense: Entry?
    let parts: [(dueDate: Day, amount: Decimal, paidOn: Day?, expense: Entry?)]
    let createdAt: Date

    init(_ document: Document) {
        parts = document.partsInOrder.map { ($0.dueDate, $0.amount, $0.paidOn, $0.expense) }
        title = document.title; sender = document.sender; notes = document.notes; path = document.path
        fileHash = document.fileHash; paymentIban = document.paymentIban; paymentReference = document.paymentReference
        kind = document.kind; member = document.member; date = document.date; amount = document.amount
        dueDate = document.dueDate; paidOn = document.paidOn; expense = document.expense; createdAt = document.createdAt
    }

    func restore(into context: ModelContext) -> Document {
        let document = Document(title: title, kind: kind, date: date)
        document.sender = sender; document.notes = notes; document.path = path; document.fileHash = fileHash
        document.paymentIban = paymentIban; document.paymentReference = paymentReference; document.member = member
        document.amount = amount; document.dueDate = dueDate; document.paidOn = paidOn; document.expense = expense
        document.createdAt = createdAt
        context.insert(document)
        document.instalments = parts.map { saved in
            let part = Instalment(dueDate: saved.dueDate, amount: saved.amount)
            part.paidOn = saved.paidOn
            part.expense = saved.expense
            context.insert(part)
            return part
        }
        return document
    }
}

extension DocumentKind {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .bill: "Bill"
        case .invoice: "Invoice"
        case .letter: "Letter"
        case .notice: "Notice"
        case .contract: "Contract"
        case .policy: "Policy"
        case .statement: "Statement"
        case .payslip: "Payslip"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .bill, .invoice: "doc.text"
        case .letter, .notice: "envelope"
        case .contract: "signature"
        case .policy: "umbrella"
        case .statement: "list.bullet.rectangle"
        case .payslip: "banknote"
        case .other: "doc"
        }
    }
}

extension AppModel {
    /// The rows selected on the current page: what the Item menu acts on.
    var currentSelection: Set<PersistentIdentifier> {
        switch sidebar {
        case .transactions: selection
        case .documents: documentSelection
        case .notes: noteSelection.map { [$0] } ?? []
        default: []
        }
    }

    func editSelection() {
        guard let id = currentSelection.first else { return }
        switch sidebar {
        case .transactions: if let entry = entry(id) { edit(entry) }
        case .documents: if let document = document(id) { edit(document) }
        default: break
        }
    }

    func deleteSelection() {
        switch sidebar {
        case .transactions: delete(selection.compactMap(entry))
        case .documents: delete(documentSelection.compactMap(document))
        case .notes: if let note = note(noteSelection) { delete(note) }
        default: break
        }
    }
}

extension AppModel {
    /// Sets the documents folder; nil goes back to `~/Documents/Keystone`.
    func setDocumentsFolder(_ url: URL?) {
        settings.documentsFolder = url?.path(percentEncoded: false) ?? ""
        save()
    }

    /// What switching to this folder means for papers already filed; nil is the default folder. Moves nothing.
    func documentsFolderChange(to url: URL?) -> DocumentsFolderChange {
        let root = url ?? Store.documentsRoot(setting: "")
        return DocumentsFolderChange.check(paths: fetch(Document.self).map(\.path), newRoot: root)
    }
}

/// The list of many files dropped at once, each with guessed details, before anything is filed (S-014).
struct BulkImport: Identifiable, Equatable {
    let id = UUID()
    var rows: [Row]

    struct Row: Identifiable, Equatable {
        let id = UUID()
        let file: URL
        var draft: DocumentDraft
        var include: Bool
        /// The paper already filed that this repeats, and how sure Keystone is.
        var duplicate: (id: PersistentIdentifier, title: String, match: DuplicateFinder.Match)?
        /// The same file came earlier in this list.
        var repeatOf: String?

        static func == (a: Row, b: Row) -> Bool {
            a.id == b.id && a.draft == b.draft && a.include == b.include && a.duplicate?.id == b.duplicate?.id && a.repeatOf == b.repeatOf
        }
    }

    /// Duplicates of filed papers, and repeats within the same drop, arrive unticked.
    init(files: [URL], filed: [Document]) {
        let facts = filed.map { PaperFacts(hash: $0.fileHash, reference: $0.paymentReference, sender: $0.sender, amount: $0.amount, date: $0.date) }
        var seen: [String: String] = [:]
        rows = files.map { file in
            let draft = DocumentDraft(file: file)
            let hash = DocumentFiler.hash(of: file) ?? ""
            var row = Row(file: file, draft: draft, include: true, duplicate: nil, repeatOf: nil)
            if let found = DuplicateFinder.find(PaperFacts(hash: hash, date: Day(draft.date)), in: facts) {
                let document = filed[found.index]
                row.duplicate = (document.persistentModelID, document.title, found.match)
                row.include = false
            } else if !hash.isEmpty, let earlier = seen[hash] {
                row.include = false
                row.repeatOf = earlier
            }
            if !hash.isEmpty, seen[hash] == nil { seen[hash] = file.lastPathComponent }
            return row
        }
    }

    var count: Int { rows.filter(\.include).count }
}

extension BulkImport.Row {
    /// After a QR-bill was read: the same reference, or the same sender, amount and date, is a repeat.
    mutating func markDuplicate(in filed: [Document], reading draft: DocumentDraft) {
        let facts = filed.map { PaperFacts(hash: $0.fileHash, reference: $0.paymentReference, sender: $0.sender, amount: $0.amount, date: $0.date) }
        let paper = PaperFacts(reference: draft.paymentReference, sender: draft.sender, amount: draft.amount, date: Day(draft.date))
        guard let found = DuplicateFinder.find(paper, in: facts) else { return }
        duplicate = (filed[found.index].persistentModelID, filed[found.index].title, found.match)
        include = false
    }
}
