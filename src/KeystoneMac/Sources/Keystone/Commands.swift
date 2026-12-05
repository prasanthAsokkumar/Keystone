import SwiftUI
import KeystoneKit

/// The menu bar (docs/DESIGN.md, command map). Every action of M1 is here with its shortcut.
struct KeystoneCommands: Commands {
    let model: AppModel

    var body: some Commands {
        SidebarCommands()
        ToolbarCommands()
        InspectorCommands()

        CommandGroup(replacing: .newItem) {
            Button("New Entry") { model.newEntry() }
                .keyboardShortcut("n")
            Menu("New") {
                Button("Expense") { model.newEntry(kind: .expense) }
                Button("Income") { model.newEntry(kind: .income) }
                Button("Transfer") { model.newEntry(kind: .transfer) }
                    .disabled(model.accounts.count < 2)
                Divider()
                Button("Account…") { model.newAccount() }
                Button("Debt…") { model.newDebt() }
                Button("Asset…") { model.newAsset() }
                Button("Pension Account…") { model.newPensionAccount() }
                Button("Savings Goal…") { model.newGoal() }
                Button("Document…") { model.newDocument() }
                Button("Insurance…") { model.newPolicy() }
                Button("Contract…") { model.newContract() }
                Button("Important Date…") { model.newDate() }
                Button("Warranty…") { model.newWarranty() }
            }
            Button("Add Documents…") { model.pickingDocuments = true }
                .keyboardShortcut("o")
            Divider()
            Button("Import from Earlier Keystone…") { model.showImport = true }
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Copy Tax Summary") { model.copyTaxSummary() }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(model.sidebar != .taxes)
        }

        CommandGroup(after: .sidebar) {
            Divider()
            Button("Previous Tab") { model.stepTab(by: -1) }
                .keyboardShortcut("[")
                .disabled(!model.hasTabs)
            Button("Next Tab") { model.stepTab(by: 1) }
                .keyboardShortcut("]")
                .disabled(!model.hasTabs)
            Button("Previous Year") { model.taxYear -= 1 }
                .keyboardShortcut("[", modifiers: [.command, .option])
                .disabled(model.sidebar != .taxes)
            Button("Next Year") { model.taxYear += 1 }
                .keyboardShortcut("]", modifiers: [.command, .option])
                .disabled(model.sidebar != .taxes || model.taxYear >= Day.today.year + 1)
        }

        CommandMenu("Go") {
            ForEach(SidebarSection.allCases, id: \.self) { section in
                ForEach(section.places) { place in
                    Button(String(localized: place.title)) { model.sidebar = place }
                        .keyboardShortcut(place.shortcut)
                }
                if section != .home { Divider() }
            }
        }

        CommandMenu("Item") {
            Button("Edit") { model.editSelection() }
                .keyboardShortcut("e")
                .disabled(model.currentSelection.count != 1)
            Button("Mark Paid") { model.markPaid(model.documentSelection.compactMap(model.document)) }
                .keyboardShortcut("k")
                .disabled(model.sidebar != .documents || !model.documentSelection.compactMap(model.document).contains(where: \.isOpenBill))
            Button("Delete") { model.deleteSelection() }
                .keyboardShortcut(.delete)
                .disabled(model.currentSelection.isEmpty)
        }
    }
}
