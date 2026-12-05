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
    let dueDate: Day?
    let paidOn: Day?
    let isOpenBill: Bool
    /// "Part 2 of 6" for a bill paid in instalments.
    let partText: String?
    let fileMissing: Bool
    /// Sorts To Pay by the next date that matters: due date for open bills, paid date otherwise.
    let toPaySort: String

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
        dueDate = document.nextDueDate
        partText = document.hasInstalments && document.isOpenBill
            ? String(localized: "Part \((document.progress.nextIndex ?? 0) + 1) of \(document.instalments.count)") : nil
        paidOn = document.paidOn
        isOpenBill = document.isOpenBill
        fileMissing = !document.path.isEmpty && !filer.exists(document.path)
        toPaySort = document.isOpenBill ? "0" + (document.nextDueDate?.iso ?? "9") : document.paidOn.map { "1" + $0.iso } ?? "2"
    }

    nonisolated static let defaultSort = [KeyPathComparator(\DocumentRow.date, order: .reverse)]
}

/// Documents: every filed paper with what is still to pay (S-011). Filters and search come with S-016.
struct DocumentsPage: View {
    @Environment(AppModel.self) private var model
    @Query private var documents: [Document]
    @State private var sortOrder: [KeyPathComparator<DocumentRow>] = DocumentRow.defaultSort

    var body: some View {
        let filer = model.filer
        let rows = documents.map { DocumentRow($0, filer: filer) }.sorted(using: sortOrder)
        VStack(alignment: .leading, spacing: 0) {
            if rows.isEmpty {
                ContentUnavailableView {
                    Label("No Documents", systemImage: "doc.text")
                } description: {
                    Text("Drop a bill, letter or notice here, or add one from a folder.")
                } actions: {
                    Button("Add Documents…") { model.pickingDocuments = true }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                header(rows)
                table(rows)
            }
            footer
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

    private func header(_ rows: [DocumentRow]) -> some View {
        let open = rows.filter(\.isOpenBill)
        let total = documents.reduce(Decimal(0)) { $0 + $1.amountLeft }
        return Text(open.isEmpty ? String(localized: "Nothing to pay")
                    : String(localized: "\(Money.exact(total)) to pay on \(open.count) bills"))
            .font(.title2.weight(.semibold).monospacedDigit())
            .padding(.horizontal, Space.margin)
            .padding(.vertical, Space.md)
            .gridProbe("headline", area: "documents")
            .gridArea("documents")
    }

    private func table(_ rows: [DocumentRow]) -> some View {
        @Bindable var model = model
        let today = Day.today
        return Table(rows, selection: $model.documentSelection, sortOrder: $sortOrder) {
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
        }
        .contextMenu(forSelectionType: PersistentIdentifier.self) { ids in
            if ids.count == 1, let id = ids.first, let document = model.document(id) {
                Button("Open") { model.open(document) }
                    .disabled(!model.filer.exists(document.path))
                Button("Show in Finder") { model.revealInFinder(document) }
                    .disabled(!model.filer.exists(document.path))
                Divider()
                if document.isOpenBill {
                    Button("Mark Paid") { model.markPaid([document]) }
                }
                Button("Edit") { model.edit(document) }
            }
            Button("Delete", role: .destructive) { model.delete(ids.compactMap(model.document)) }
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
