import SwiftData
import SwiftUI
import KeystoneKit

/// Add Documents with many files: one row each with guessed details; papers already filed arrive unticked (S-014).
struct BulkImportSheet: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]

    var body: some View {
        if let bulk = model.bulkImport {
            VStack(alignment: .leading, spacing: Space.md) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("Add \(bulk.rows.count) Documents")
                        .font(.title3.weight(.semibold))
                    Text("Check the type, member and title of each. Keystone files them as Member/Year/Type/Date Title.")
                        .foregroundStyle(.secondary)
                }
                Table(bulk.rows) {
                    TableColumn("File") { row in fileCell(row) }
                        .width(min: 180, ideal: 240)
                    TableColumn("Type") { row in
                        Picker("Type", selection: binding(row).draft.kind) {
                            ForEach(DocumentKind.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .disabled(!row.include)
                    }
                    .width(min: 96, ideal: 110)
                    TableColumn("Member") { row in
                        Picker("Member", selection: binding(row).draft.member) {
                            if !model.isRestricted { Text("Household").tag(PersistentIdentifier?.none) }
                            ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                        }
                        .labelsHidden()
                        .disabled(!row.include)
                    }
                    .width(min: 96, ideal: 130)
                    TableColumn("Title") { row in
                        TextField("Title", text: binding(row).draft.title, prompt: Text(row.draft.kind.title))
                            .labelsHidden()
                            .disabled(!row.include)
                    }
                    .width(min: 140, ideal: 200)
                    TableColumn("Date") { row in
                        DatePicker("Date", selection: binding(row).draft.date, displayedComponents: .date)
                            .labelsHidden()
                            .disabled(!row.include)
                    }
                    .width(min: 120, ideal: 128)
                }
                .tableStyle(.bordered(alternatesRowBackgrounds: true))
                HStack {
                    Spacer()
                    Button("Cancel") { model.bulkImport = nil }
                        .keyboardShortcut(.cancelAction)
                    Button(bulk.count == 1 ? "File 1 Document" : "File \(bulk.count) Documents") { model.saveBulkImport() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                        .disabled(bulk.count == 0)
                }
            }
            .padding(Space.xl)
            .frame(width: Layout.reviewSheetWidth, height: Layout.reviewSheetHeight)
            .noInitialFocus()
        }
    }

    /// The row's tick and file name; a repeat says what it repeats, with Show It / Skip / File Anyway.
    @ViewBuilder
    private func fileCell(_ row: BulkImport.Row) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Toggle(isOn: binding(row).include) {
                Text(row.file.lastPathComponent)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(row.file.lastPathComponent)
            }
            .toggleStyle(.checkbox)
            if let duplicate = row.duplicate {
                Text(duplicateText(duplicate.title, duplicate.match))
                    .font(.caption)
                    .foregroundStyle(Tone.warning)
                    .lineLimit(2)
                HStack(spacing: Space.sm) {
                    Button("Show It") { model.showFiled(duplicate.id) }
                    Button(row.include ? "Skip" : "File Anyway") { binding(row).include.wrappedValue.toggle() }
                }
                .buttonStyle(.link)
                .font(.caption)
            } else if let earlier = row.repeatOf {
                Text("The same file as \(earlier).")
                    .font(.caption)
                    .foregroundStyle(Tone.warning)
                    .lineLimit(2)
            }
        }
    }

    /// A row's live value; while the sheet closes the list is gone, so the row as drawn stands in.
    private func binding(_ row: BulkImport.Row) -> Binding<BulkImport.Row> {
        Binding {
            model.bulkImport?.rows.first { $0.id == row.id } ?? row
        } set: { new in
            if let index = model.bulkImport?.rows.firstIndex(where: { $0.id == row.id }) { model.bulkImport?.rows[index] = new }
        }
    }

    private func duplicateText(_ title: String, _ match: DuplicateFinder.Match) -> String {
        switch match {
        case .sameFile: String(localized: "Already filed as “\(title)”.")
        case .sameBill: String(localized: "The same bill as “\(title)”.")
        case .similar: String(localized: "Looks like “\(title)”: same sender, amount and date.")
        }
    }
}
