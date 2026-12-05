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
    var category = "Bills"
    var showErrors = false

    var amount: Decimal? { Money.parse(amountText) }
    var titleError: String? {
        title.trimmingCharacters(in: .whitespaces).isEmpty && file == nil && editing == nil
            ? String(localized: "Give the document a title or add its file.") : nil
    }
    var amountError: String? {
        guard kind.isPayable, !amountText.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return (amount ?? 0) > 0 ? nil : String(localized: "Enter an amount above zero, or leave it empty.")
    }
    var isValid: Bool { titleError == nil && amountError == nil }

    init(file: URL? = nil) {
        self.file = file
        if let file {
            title = file.deletingPathExtension().lastPathComponent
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
        addToExpenses = document.expense != nil
        category = document.expense?.category ?? "Bills"
    }
}

extension AppModel {
    var documentsRoot: URL { Store.documentsRoot(setting: settings.documentsFolder) }
    var filer: DocumentFiler { DocumentFiler(root: documentsRoot) }

    func document(_ id: PersistentIdentifier?) -> Document? { id.flatMap { context.model(for: $0) as? Document } }

    /// Opens the document form, with a file when one was dropped or picked.
    func newDocument(file: URL? = nil) {
        closeForms()
        var draft = DocumentDraft(file: file)
        draft.kind = .bill
        documentForm = draft
        sidebar = .documents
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
        document.paidOn = draft.kind.isPayable && draft.paid ? Day(draft.paidDate) : nil
        document.notes = draft.notes
        syncExpense(of: document, add: draft.addToExpenses, category: draft.category)
        do {
            if draft.editing == nil {
                if let file = draft.file {
                    document.fileHash = DocumentFiler.hash(of: file) ?? ""
                    document.path = try filer.add(file, kind: document.kind, title: document.title, date: document.date, person: member?.name)
                }
                context.insert(document)
            } else if !document.path.isEmpty {
                document.path = try filer.refile(document.path, kind: document.kind, title: document.title,
                                                 date: document.date, person: member?.name)
            }
        } catch {
            draft.showErrors = true
            documentForm = draft
            notice = Notice(text: String(localized: "Keystone could not file “\(document.title)”: \(error.localizedDescription)"))
            return nil
        }
        save()
        sidebar = .documents
        highlighted = document.persistentModelID
        documentSelection = [document.persistentModelID]
        documentForm = nil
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
        guard add, document.kind.isPayable, let amount = document.amount, amount > 0 else {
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
        expense.summary = document.sender.isEmpty ? document.title : "\(document.sender): \(document.title)"
        expense.amount = amount
        expense.kind = .expense
        expense.recurrence = .oneTime
        expense.date = document.dueDate ?? document.date
        expense.member = document.member
        expense.category = Categories.normalize(category.isEmpty ? "Bills" : category)
    }

    /// Ticks bills off as paid today. Their expenses stay as they are. Undo unticks them.
    func markPaid(_ documents: [Document], on day: Day = .today) {
        let open = documents.filter { $0.kind.isPayable && !$0.isPaid }
        guard !open.isEmpty else { return }
        open.forEach { $0.paidOn = day }
        save()
        let ids = open.map(\.persistentModelID)
        let text = open.count == 1 ? String(localized: "Marked “\(open[0].title)” paid") : String(localized: "Marked \(open.count) bills paid")
        registerUndo(String(localized: "Mark Paid"), notice: text) { model in
            ids.compactMap(model.document).forEach { $0.paidOn = nil }
            model.save()
            model.notice = nil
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

    /// Files dropped on the window or picked with Add Documents… One opens the form; several come with S-014.
    func receive(files: [URL]) {
        let files = files.filter { !$0.hasDirectoryPath }
        guard let first = files.first else { return }
        newDocument(file: first)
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
    let createdAt: Date

    init(_ document: Document) {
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
}
