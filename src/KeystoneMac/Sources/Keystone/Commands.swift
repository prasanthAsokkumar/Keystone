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
            Button("Previous Tab") { step(-1) }
                .keyboardShortcut("[")
                .disabled(model.sidebar != .transactions)
            Button("Next Tab") { step(1) }
                .keyboardShortcut("]")
                .disabled(model.sidebar != .transactions)
        }

        CommandMenu("Go") {
            ForEach(Array(SidebarItem.allCases.enumerated()), id: \.element) { index, page in
                Button(String(localized: page.title)) { model.sidebar = page }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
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

    private func step(_ by: Int) {
        let tabs = TransactionsTab.visible(accounts: model.accounts.count)
        guard let index = tabs.firstIndex(of: model.transactionsTab) else { return }
        model.transactionsTab = tabs[(index + by + tabs.count) % tabs.count]
    }
}

extension TransactionsTab {
    /// Transfers only once there are two accounts to move money between.
    static func visible(accounts: Int) -> [TransactionsTab] {
        allCases.filter { $0 != .transfers || accounts > 1 }
    }
}
