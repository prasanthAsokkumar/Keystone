import SwiftData
import SwiftUI
import KeystoneKit

/// Import Bank Statement (S-048): every booking found, ticked unless it came in before; Add puts the ticked ones in.
struct StatementSheet: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Account.order) private var accounts: [Account]

    var body: some View {
        if let review = model.statementReview {
            VStack(alignment: .leading, spacing: Space.md) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("Import Bank Statement")
                        .font(.title3.weight(.semibold))
                    Text(summary(review))
                        .foregroundStyle(.secondary)
                }
                if accounts.count > 1 {
                    Picker("Into", selection: binding.account) {
                        ForEach(accounts) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                    }
                    .fixedSize()
                }
                Table(review.rows) {
                    TableColumn("Booking") { row in bookingCell(row) }
                        .width(min: 260, ideal: 380)
                    TableColumn("Date") { row in
                        Text(Formats.date(row.line.date)).monospacedDigit().foregroundStyle(row.isDuplicate ? .secondary : .primary)
                    }
                    .width(min: 88, ideal: 100)
                    TableColumn("Category") { row in categoryCell(row) }
                        .width(min: 120, ideal: 150)
                    TableColumn("Amount") { row in
                        Text(row.line.amount > 0 ? Money.signed(row.line.amount, cents: true) : Money.text(row.line.amount, cents: true))
                            .monospacedDigit()
                            .foregroundStyle(row.isDuplicate ? AnyShapeStyle(.secondary)
                                             : row.line.amount > 0 && !row.isTransfer ? AnyShapeStyle(Tone.income) : AnyShapeStyle(.primary))
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(min: 96, ideal: 110)
                }
                .tableStyle(.bordered(alternatesRowBackgrounds: true))
                HStack {
                    Button(review.ticked.count == review.rows.filter({ !$0.isDuplicate }).count ? "Untick All" : "Tick All") {
                        toggleAll(review)
                    }
                    .disabled(review.rows.allSatisfy(\.isDuplicate))
                    Spacer()
                    Button("Cancel") { model.statementReview = nil }
                        .keyboardShortcut(.cancelAction)
                    Button(Formats.inflected(AttributedString(localized: "Add ^[\(review.ticked.count) Entry](inflect: true)"))) {
                        model.addStatement()
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(review.ticked.isEmpty)
                }
            }
            .padding(Space.xl)
            .frame(width: Layout.reviewSheetWidth, height: Layout.reviewSheetHeight)
            .noInitialFocus()
        }
    }

    /// "Statement.csv · 12 bookings · 3 already imported".
    private func summary(_ review: StatementReview) -> String {
        var parts = [review.fileName, Formats.inflected(AttributedString(localized: "^[\(review.rows.count) booking](inflect: true)"))]
        if review.duplicates > 0 { parts.append(String(localized: "\(review.duplicates) already imported")) }
        if let closing = review.closingBalance { parts.append(String(localized: "balance at the end \(Money.text(closing, cents: true))")) }
        return parts.joined(separator: " · ")
    }

    private func bookingCell(_ row: StatementRow) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Toggle(isOn: tick(row)) {
                Text(row.line.text.isEmpty ? String(localized: "No description") : row.line.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(row.line.text)
            }
            .toggleStyle(.checkbox)
            .disabled(row.isDuplicate)
            if row.isDuplicate {
                Text("Already imported").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func categoryCell(_ row: StatementRow) -> some View {
        if row.isTransfer {
            Text("Transfer").foregroundStyle(.secondary)
        } else {
            TextField("Category", text: category(row), prompt: Text("Category"))
                .labelsHidden()
                .disabled(!row.isTicked || row.isDuplicate)
                .textInputSuggestions(Categories.suggestions(for: row.line.amount > 0 ? .income : .expense, used: []), id: \.self) {
                    Text($0)
                }
        }
    }

    private var binding: Binding<StatementReview> {
        Binding { model.statementReview ?? StatementReview(fileName: "", rows: []) } set: { model.statementReview = $0 }
    }

    private func index(_ row: StatementRow) -> Int? { model.statementReview?.rows.firstIndex { $0.id == row.id } }

    private func tick(_ row: StatementRow) -> Binding<Bool> {
        Binding { index(row).map { model.statementReview?.rows[$0].isTicked ?? false } ?? row.isTicked } set: { value in
            if let i = index(row) { model.statementReview?.rows[i].isTicked = value }
        }
    }

    private func category(_ row: StatementRow) -> Binding<String> {
        Binding { index(row).map { model.statementReview?.rows[$0].category ?? "" } ?? row.category } set: { value in
            if let i = index(row) { model.statementReview?.rows[i].category = value }
        }
    }

    private func toggleAll(_ review: StatementReview) {
        let open = review.rows.filter { !$0.isDuplicate }
        let tick = review.ticked.count < open.count
        for i in review.rows.indices where !review.rows[i].isDuplicate { model.statementReview?.rows[i].isTicked = tick }
    }
}
