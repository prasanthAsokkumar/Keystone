import SwiftData
import SwiftUI
import KeystoneKit

/// Transactions: Income · Expenses · Recurring · Transfers, each with a headline, filters, a table and totals (S-005).
struct TransactionsPage: View {
    @Environment(AppModel.self) private var model
    @Query private var accounts: [Account]
    @Query private var entries: [Entry]
    @State private var filter = EntryFilter()

    private var orderedAccounts: [Account] { accounts.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }
    private var tab: TransactionsTab { model.transactionsTab }
    /// Each tab remembers its own sort (S-049).
    private var sortBinding: Binding<[KeyPathComparator<EntryRow>]> {
        model.tableSort(SortedList(rawValue: tab.rawValue) ?? .expenses, EntryRow.table)
    }
    private var allRows: [EntryRow] {
        let main = orderedAccounts.first
        return entries.filter { model.inView($0.member) }.filter(tab.lists).map { EntryRow($0, mainAccount: main, showsAccount: !model.isRestricted) }
    }

    var body: some View {
        @Bindable var model = model
        let all = allRows
        let rows = all.filter(filter.matches).sorted(using: sortBinding.wrappedValue)
        VStack(alignment: .leading, spacing: 0) {
            if tab == .year {
                YearTab()
            } else if all.isEmpty {
                ContentUnavailableView {
                    Label(tab.emptyTitle, systemImage: tab.symbol)
                } description: {
                    Text(tab.emptyText)
                } actions: {
                    Button(tab.newTitle) { model.newEntry() }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                header(all: all)
                if rows.isEmpty {
                    ContentUnavailableView {
                        Label("No Entries Match", systemImage: "line.3.horizontal.decrease.circle")
                    } actions: {
                        Button("Clear Filters") { filter = EntryFilter() }
                    }
                } else {
                    table(rows)
                }
                footer(shown: rows, total: all.count)
            }
        }
        .navigationTitle("Transactions")
        .navigationSubtitle(tab == .year ? model.yearLabel(model.yearReport()) : String(localized: tab.title))
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Tab", selection: $model.transactionsTab) {
                    ForEach(model.transactionTabs) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Previous and next tab: Command-[ and Command-]")
            }
            if tab == .year {
                ToolbarItem {
                    ControlGroup {
                        Button("Previous Year", systemImage: "chevron.left") { model.stepReportYear(by: -1) }
                            .help("Previous year (Option-Command-[)")
                        Button("Next Year", systemImage: "chevron.right") { model.stepReportYear(by: 1) }
                            .help("Next year (Option-Command-])")
                    }
                }
                ToolbarItem {
                    Button("This Year") { model.reportStartYear = nil }
                        .disabled(model.reportStartYear == nil)
                        .help("Back to the current financial year")
                }
                ToolbarItem {
                    Menu("Export", systemImage: "square.and.arrow.up") {
                        Button("Bookings as CSV…") { model.exportYear(asPDF: false) }
                        Button("Summary as PDF…") { model.exportYear(asPDF: true) }
                    }
                    .help("Export the year")
                }
            } else {
                ToolbarItem {
                    Button(tab.newTitle, systemImage: "plus") { model.newEntry() }
                        .help("\(tab.newTitle) (Command-N)")
                }
            }
        }
        .onChange(of: model.transactionsTab) { filter = EntryFilter() }
        .onChange(of: accounts.count) {
            if !model.transactionTabs.contains(tab) { model.transactionsTab = .income }
        }
    }

    private func header(all: [EntryRow]) -> some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Text(tab.headline(entries.filter { model.inView($0.member) }, today: .today))
                .font(.title2.weight(.semibold).monospacedDigit())
                .gridProbe("headline", area: "transactions")
            FilterBar(filter: $filter, rows: all, showsMember: tab != .transfers, showsAccount: !model.isRestricted)
                .gridProbe("filters", area: "transactions")
        }
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.md)
        .gridArea("transactions")
    }

    private func table(_ rows: [EntryRow]) -> some View {
        @Bindable var model = model
        return Table(of: EntryRow.self, selection: $model.selection, sortOrder: sortBinding) {
            TableColumn("Description", value: \.summary) { row in
                Text(row.summary).help(row.summary).accessibilityLabel(row.spoken)
            }
            .width(min: 120, ideal: 220)
            TableColumn(tab == .transfers ? "From → To" : "Category", value: \.category) { row in
                if row.kind == .transfer {
                    Text("\(row.account) → \(row.toAccount)")
                        .accessibilityLabel(String(localized: "\(row.account) to \(row.toAccount)"))
                } else {
                    Text(Categories.display(row.category))
                }
            }
            .width(min: 88, ideal: 150)
            TableColumn(tab.isRecurringList ? "Starts On" : "Date", value: \.date) { row in
                Text(Formats.date(row.date)).monospacedDigit()
            }
            .width(min: 84, ideal: 104)
            if !model.isRestricted {
                TableColumn("Account", value: \.account) { row in
                    Text(row.kind == .transfer ? "" : row.account)
                }
                .width(min: 72, ideal: 128)
            }
            TableColumn("Member", value: \.member) { row in
                Text(row.kind == .transfer ? "" : row.member)
            }
            .width(min: 56, ideal: 100)
            TableColumn("Amount", value: \.amount) { row in
                Text(row.amountText)
                    .monospacedDigit()
                    .foregroundStyle(row.kind == .income ? Tone.income : .primary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 96, ideal: 128)
        } rows: {
            // Rows drag onto the sidebar's Insurance and Taxes (S-058); the text is built only when a drag starts.
            ForEach(rows) { row in
                TableRow(row).itemProvider { NSItemProvider(object: model.dragText(entry: row.id) as NSString) }
            }
        }
        .contextMenu(forSelectionType: PersistentIdentifier.self) { ids in
            let entries = ids.compactMap(model.entry)
            if ids.count == 1, let entry = entries.first {
                Button("Edit") { model.edit(entry) }
            }
            if entries.contains(where: { $0.kind != .transfer }) {
                Menu("Move To") {
                    ForEach(EntryDropTarget.allCases, id: \.self) { target in
                        Button(String(localized: target.title)) { model.move(entries, to: target) }
                    }
                }
            }
            Divider()
            Button("Delete", role: .destructive) { model.delete(entries) }
        } primaryAction: { ids in
            if let id = ids.first, let entry = model.entry(id) { model.edit(entry) }
        }
        .onDeleteCommand { model.delete(model.selection.compactMap(model.entry)) }
    }

    private func footer(shown: [EntryRow], total: Int) -> some View {
        let oneTime = shown.filter { !$0.recurrence.isRecurring }.reduce(Decimal(0)) { $0 + $1.amount }
        let monthly = shown.filter(\.recurrence.isRecurring)
            .reduce(Decimal(0)) { $0 + $1.amount / Decimal($1.recurrence.intervalMonths) }
        var parts = [String(localized: "\(shown.count) of \(total) entries")]
        if oneTime != 0 { parts.append(String(localized: "One-time: \(Money.text(oneTime))")) }
        if monthly != 0 { parts.append(String(localized: "A month: \(Money.text(monthly))")) }
        return Text(parts.joined(separator: " · "))
            .font(.callout.monospacedDigit())
            .foregroundStyle(.secondary)
            .padding(.horizontal, Space.margin)
            .padding(.vertical, Space.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension TransactionsTab {
    /// Tabs whose entries mostly recur, so the date column is when they start.
    var isRecurringList: Bool { self == .recurring }
}

extension Categories {
    /// The built-in categories' names as shown. Written out here, not looked up by the stored English text, so the
    /// String Catalog sees every one of them (S-055).
    private static let names: [String: LocalizedStringResource] = [
        "Rent": "Rent", "Bills": "Bills", "Health insurance": "Health insurance", "Other insurance": "Other insurance",
        "Groceries": "Groceries", "Transport": "Transport", "Subscriptions": "Subscriptions", "Taxes": "Taxes",
        "Pillar 3a": "Pillar 3a", "Pension fund buy-in": "Pension fund buy-in", "Childcare": "Childcare",
        "Medical costs": "Medical costs", "Donations": "Donations", "Other": "Other",
        "Salary": "Salary", "Freelance": "Freelance", "Investments": "Investments",
    ]

    /// A category as shown: built-in ones are stored in English and shown in the app's language; the household's
    /// own as typed.
    static func display(_ category: String) -> String {
        names[category].map { String(localized: $0) } ?? category
    }

    /// What to store for a typed category: a built-in one typed in the app's language ("Lohn") is kept in English
    /// ("Salary"), so it still counts for taxes and reports.
    static func stored(_ typed: String) -> String {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = names.first { String(localized: $0.value).caseInsensitiveCompare(trimmed) == .orderedSame }
        return shown?.key ?? normalize(trimmed)
    }
}
