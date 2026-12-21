import SwiftData
import SwiftUI
import KeystoneKit

/// One row of the Documents table, built from a `Document` so the table can sort plain values.
nonisolated struct DocumentRow: Identifiable, Sendable {
    let id: PersistentIdentifier
    let title: String
    let kind: DocumentKind
    let kindText: String
    let sender: String
    let member: String
    let date: Day
    let amount: Decimal
    /// All that is still open, every instalment; `amount` is only the next one.
    let amountLeft: Decimal
    let dueDate: Day?
    let paidOn: Day?
    let isOpenBill: Bool
    /// "Part 2 of 6" for a bill paid in instalments.
    let partText: String?
    let fileMissing: Bool
    /// Sorts To Pay by the next date that matters: due date for open bills, paid date otherwise.
    let toPaySort: String
    let isPaidBill: Bool
    let pastKeeping: Bool
    let isInsurance: Bool
    let isTax: Bool
    /// Title, sender, notes and the file's words, for search.
    let searchable: [String]

    @MainActor
    init(_ document: Document, filer: DocumentFiler) {
        id = document.persistentModelID
        title = document.title
        kind = document.kind
        kindText = String(localized: document.kind.title)
        sender = document.sender
        member = document.member?.name ?? ""
        date = document.date
        amount = document.nextAmount
        amountLeft = document.amountLeft
        dueDate = document.nextDueDate
        partText = document.hasInstalments && document.isOpenBill
            ? String(localized: "Part \((document.progress.nextIndex ?? 0) + 1) of \(document.instalments.count)") : nil
        paidOn = document.paidOn
        isOpenBill = document.isOpenBill
        fileMissing = !document.path.isEmpty && !filer.exists(document.path)
        isPaidBill = document.kind.isPayable && document.isPaid
        pastKeeping = document.canBeThrownAway(today: .today)
        isInsurance = document.isInsurancePaper
        isTax = document.isTaxPaper
        searchable = [document.title, document.sender, document.notes, document.text]
        toPaySort = document.isOpenBill ? "0" + (document.nextDueDate?.iso ?? "9") : document.paidOn.map { "1" + $0.iso } ?? "2"
    }

    nonisolated static let defaultSort = [KeyPathComparator(\DocumentRow.date, order: .reverse)]

    /// The table's column titles, by name, for the remembered sort (S-049).
    static var table: TableColumns<DocumentRow> {
        TableColumns(columns: [("title", { KeyPathComparator(\DocumentRow.title, order: $0) }),
                               ("kind", { KeyPathComparator(\DocumentRow.kindText, order: $0) }),
                               ("member", { KeyPathComparator(\DocumentRow.member, order: $0) }),
                               ("date", { KeyPathComparator(\DocumentRow.date, order: $0) }),
                               ("toPay", { KeyPathComparator(\DocumentRow.toPaySort, order: $0) })],
                     fallback: defaultSort)
    }
}

/// What the Documents filter row narrows to (S-016).
struct DocumentFilter: Equatable {
    enum Status: String, CaseIterable { case toPay, paid, pastKeeping }
    enum Topic: String, CaseIterable { case insurance, taxes }

    var text = ""
    var member: String?
    var kind: DocumentKind?
    var status: Status?
    var topic: Topic?

    var isActive: Bool { self != DocumentFilter() }

    func matches(_ row: DocumentRow) -> Bool {
        (member == nil || row.member == member)
            && (kind == nil || row.kind == kind)
            && (status == nil || status == .toPay && row.isOpenBill || status == .paid && row.isPaidBill || status == .pastKeeping && row.pastKeeping)
            && (topic == nil || topic == .insurance && row.isInsurance || topic == .taxes && row.isTax)
            && DocumentSearch.matches(text, in: row.searchable)
    }

    /// What is still to pay on the documents the filters leave.
    func headline(_ shown: [DocumentRow]) -> String {
        let open = shown.filter(\.isOpenBill)
        if open.isEmpty { return isActive ? String(localized: "Nothing to pay in this selection") : String(localized: "Nothing to pay") }
        return String(localized: "\(Money.exact(open.reduce(0) { $0 + $1.amountLeft })) to pay on \(open.count) bills")
    }
}

/// Documents: every filed paper with what is still to pay, with search and filters (S-011, S-016).
struct DocumentsPage: View {
    @Environment(AppModel.self) private var model
    @Query private var documents: [Document]
    @Query(sort: \Member.createdAt) private var members: [Member]
    @State var filter = DocumentFilter()

    var body: some View {
        let filer = model.filer
        let all = documents.filter { model.inView($0.member) }.map { DocumentRow($0, filer: filer) }
        let sortOrder = model.tableSort(.documents, DocumentRow.table)
        let rows = all.filter(filter.matches).sorted(using: sortOrder.wrappedValue)
        VStack(alignment: .leading, spacing: 0) {
            if !model.inboxFiles.isEmpty, !model.isRestricted { InboxBar() }
            if all.isEmpty {
                ContentUnavailableView {
                    Label("No Documents", systemImage: "doc.text")
                } description: {
                    Text("Drop a bill, letter or notice here, or add one from a folder.")
                } actions: {
                    Button("Add Documents…") { model.pickingDocuments = true }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                header(all, shown: rows)
                if rows.isEmpty {
                    ContentUnavailableView {
                        Label("No Documents Match", systemImage: "line.3.horizontal.decrease.circle")
                    } description: {
                        if !filter.text.isEmpty { Text("Search looks in titles, senders, notes and the words inside the files.") }
                    } actions: {
                        Button("Clear Filters") { filter = DocumentFilter() }
                    }
                } else {
                    table(rows)
                }
            }
            if !model.isRestricted { footer }
        }
        .navigationTitle("Documents")
        .navigationSubtitle(Text("\(rows.count) documents"))
        .toolbar {
            ToolbarItem {
                Button("Add Documents…", systemImage: "plus") { model.pickingDocuments = true }
                    .help("Add Documents… (Command-O). You can also drop files on the window.")
            }
        }
    }

    private func header(_ rows: [DocumentRow], shown: [DocumentRow]) -> some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Text(filter.headline(shown))
                .font(.title2.weight(.semibold).monospacedDigit())
                .gridProbe("headline", area: "documents")
            filters(rows)
                .gridProbe("filters", area: "documents")
        }
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.md)
        .gridArea("documents")
    }

    private func filters(_ rows: [DocumentRow]) -> some View {
        HStack(spacing: Space.sm) {
            TextField("Search", text: $filter.text, prompt: Text("Search titles, senders and text"))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: Layout.filterSearchWidth)
            Group {
            Picker("Member", selection: $filter.member) {
                Text("Any Member").tag(String?.none)
                Divider()
                ForEach(Array(Set(rows.map(\.member)).filter { !$0.isEmpty }).sorted(), id: \.self) { Text($0).tag(String?.some($0)) }
            }
            Picker("Type", selection: $filter.kind) {
                Text("Any Type").tag(DocumentKind?.none)
                Divider()
                ForEach(DocumentKind.allCases, id: \.self) { Text($0.title).tag(DocumentKind?.some($0)) }
            }
            Picker("Status", selection: $filter.status) {
                Text("Any Status").tag(DocumentFilter.Status?.none)
                Divider()
                Text("To Pay").tag(DocumentFilter.Status?.some(.toPay))
                Text("Paid").tag(DocumentFilter.Status?.some(.paid))
                Text("Past Keeping Time").tag(DocumentFilter.Status?.some(.pastKeeping))
            }
            .help("Past Keeping Time: bills 5 years after paying, tax papers 10, letters 2. Payslips, contracts and policies are kept. A guide, not advice.")
            Picker("Topic", selection: $filter.topic) {
                Text("Any Topic").tag(DocumentFilter.Topic?.none)
                Divider()
                Text("Insurance").tag(DocumentFilter.Topic?.some(.insurance))
                Text("Taxes").tag(DocumentFilter.Topic?.some(.taxes))
            }
            }
            // Each menu as wide as its title, like the Transactions filters.
            .fixedSize()
            if filter.isActive {
                Button("Clear Filters") { filter = DocumentFilter() }
                    .buttonStyle(.link)
            }
            Spacer(minLength: 0)
        }
        .pickerStyle(.menu)
        .labelsHidden()
    }

    private func table(_ rows: [DocumentRow]) -> some View {
        @Bindable var model = model
        let today = Day.today
        return Table(of: DocumentRow.self, selection: $model.documentSelection, sortOrder: model.tableSort(.documents, DocumentRow.table)) {
            TableColumn("Title", value: \.title) { row in
                HStack(spacing: Space.xs) {
                    Text(row.title).help(row.title)
                    if row.fileMissing {
                        Label("File Not Found", systemImage: "exclamationmark.triangle")
                            .labelStyle(.iconOnly)
                            .foregroundStyle(Tone.warning)
                            .help("The file is no longer in the documents folder.")
                    }
                }
            }
            .width(min: 120, ideal: 240)
            TableColumn("Type · From", value: \.kindText) { row in
                Text(row.sender.isEmpty ? row.kindText : "\(row.kindText) · \(row.sender)")
            }
            .width(min: 88, ideal: 180)
            TableColumn("Member", value: \.member) { row in
                Text(row.member)
            }
            .width(min: 56, ideal: 96)
            TableColumn("Date", value: \.date) { row in
                Text(Formats.date(row.date)).monospacedDigit()
            }
            .width(min: 84, ideal: 104)
            TableColumn("To Pay", value: \.toPaySort) { row in
                toPay(row, today: today)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 120, ideal: 240)
        } rows: {
            // Rows drag onto the sidebar's Insurance, Taxes and Documents (S-058).
            ForEach(rows) { row in
                TableRow(row).itemProvider { NSItemProvider(object: model.dragText(document: row.id) as NSString) }
            }
        }
        .contextMenu(forSelectionType: PersistentIdentifier.self) { ids in
            if ids.count == 1, let id = ids.first, let document = model.document(id) {
                Button("Open") { model.open(document) }
                    .disabled(!model.filer.exists(document.path))
                if !model.isRestricted {
                    Button("Show in Finder") { model.revealInFinder(document) }
                        .disabled(!model.filer.exists(document.path))
                }
                Divider()
                if document.isOpenBill {
                    Button("Mark Paid") { model.markPaid([document]) }
                    if !model.isRestricted { Menu("Handle It") { BillActions(bill: document) } }
                }
                Button("Edit") { model.edit(document) }
                Button("Add Warranty…") { model.newWarranty(receipt: document) }
                if document.kind.isPayable, !model.isClaimable(document) {
                    Button("Claim from Health Insurer") { model.trackClaim(document) }
                }
                if model.ai != nil {
                    Button("Suggest Entries…") { model.suggestEntries(from: document) }
                        .disabled(!model.filer.exists(document.path))
                }
            }
            let documents = ids.compactMap(model.document)
            if !documents.isEmpty {
                if !model.isRestricted {
                    Menu("Member") {
                        Button("Shared") { model.give(documents, to: nil) }
                        Divider()
                        ForEach(members) { member in
                            Button(member.name) { model.give(documents, to: member) }
                        }
                    }
                }
                Menu("List Under") {
                    ForEach(PaperSection.allCases, id: \.self) { section in
                        Button(String(localized: section.title)) { model.move(documents, to: section) }
                    }
                }
            }
            Divider()
            Button("Delete", role: .destructive) { model.delete(documents) }
        } primaryAction: { ids in
            if let id = ids.first, let document = model.document(id) { model.edit(document) }
        }
        .onDeleteCommand { model.delete(model.documentSelection.compactMap(model.document)) }
    }

    @ViewBuilder
    private func toPay(_ row: DocumentRow, today: Day) -> some View {
        if let paid = row.paidOn {
            Text("Paid \(Formats.date(paid))").foregroundStyle(Tone.income)
        } else if row.isOpenBill {
            // One line, so every row keeps the table's height.
            HStack(spacing: Space.sm) {
                if let part = row.partText {
                    Text(part).foregroundStyle(.secondary).lineLimit(1)
                }
                if let due = row.dueDate {
                    Text(due < today ? "Overdue \(Formats.date(due))" : "Due \(Formats.date(due))")
                        .foregroundStyle(due < today ? Tone.negative : .secondary)
                        .lineLimit(1)
                }
                // The amount never truncates; the date gives way first.
                Text(Money.exact(row.amount)).monospacedDigit().fixedSize().layoutPriority(1)
            }
        }
    }

    private var footer: some View {
        HStack {
            Label(model.documentsRoot.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~"),
                  systemImage: "folder")
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button("Show in Finder") { model.openDocumentsFolder() }
                .buttonStyle(.link)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.sm)
    }
}

/// Scans waiting in the inbox folder, above the Documents table (S-053).
private struct InboxBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Space.sm) {
            Label(model.inboxTitle, systemImage: "tray.full")
                .font(.headline)
            Text(model.inboxFiles.prefix(3).map(\.lastPathComponent).joined(separator: ", "))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: Space.sm)
            Button("Show in Finder") { model.showInboxInFinder() }
            Button("Review Inbox") { model.reviewInbox() }
                .buttonStyle(.borderedProminent)
                .help("See what Keystone prepared for each scan (Shift-Command-O)")
        }
        .gridProbe("inbox", area: "inbox")
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.sm)
        .background(.quaternary.opacity(0.5))
        .gridArea("inbox")
    }
}
