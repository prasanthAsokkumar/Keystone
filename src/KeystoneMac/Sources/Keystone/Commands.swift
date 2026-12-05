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
            }
            Divider()
            Button("Import from Earlier Keystone…") { model.showImport = true }
        }

        CommandGroup(after: .sidebar) {
            Divider()
            Button("Previous Tab") { model.stepTab(by: -1) }
                .keyboardShortcut("[")
                .disabled(!model.hasTabs)
            Button("Next Tab") { model.stepTab(by: 1) }
                .keyboardShortcut("]")
                .disabled(!model.hasTabs)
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
            Button("Edit") {
                if let id = model.selection.first, let entry = model.entry(id) { model.edit(entry) }
            }
            .keyboardShortcut("e")
            .disabled(model.sidebar != .transactions || model.selection.count != 1)
            Button("Delete") {
                model.delete(model.selection.compactMap(model.entry))
            }
            .keyboardShortcut(.delete)
            .disabled(model.sidebar != .transactions || model.selection.isEmpty)
        }
    }
}
