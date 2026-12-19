import SwiftUI
import KeystoneKit

/// The menu bar (docs/DESIGN.md, command map). Every action of M1 is here with its shortcut.
struct KeystoneCommands: Commands {
    let model: AppModel

    var body: some Commands {
        SidebarCommands()
        ToolbarCommands()
        // Keystone's own Show/Hide Inspector (below), so a hide from the menu closes the form directly and the panel's
        // own "collapsed" reports can be told apart from it (`AppModel.panelReported`).

        CommandGroup(replacing: .newItem) {
            // Nothing acts on the data past the lock (S-051).
            Group {
                Button("New Entry") { model.newEntry() }
                    .keyboardShortcut("n")
                Button(model.mainNewThing.newTitle) { model.create(model.mainNewThing) }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(!model.canCreate(model.mainNewThing))
                Menu("New") {
                    ForEach(Array(NewThing.menuGroups.enumerated()), id: \.offset) { index, group in
                        if index > 0 { Divider() }
                        ForEach(group, id: \.self) { thing in
                            Button(thing.menuTitle) { model.create(thing) }
                                .disabled(!model.canCreate(thing))
                        }
                    }
                }
                Button("Add Documents…") { model.pickingDocuments = true }
                    .keyboardShortcut("o")
                Button("Review Inbox") { model.reviewInbox() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                    .disabled(model.isRestricted)
                Button("Approve All Ready Papers") { model.approve(model.readyMail) }
                    .keyboardShortcut("o", modifiers: [.command, .option])
                    .disabled(model.readyMail.isEmpty || model.isRestricted)
                Button("Import Bank Statement…") { model.importStatement() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(model.isRestricted)
                Button("Check Filed Insurance Papers") { model.checkFiledPapers() }
                    .keyboardShortcut("k", modifiers: [.command, .shift])
                    .disabled(model.paperCheck != nil || model.isRestricted)
                Button("Sync with Calendar Now") { model.syncCalendar() }
                    .keyboardShortcut("s", modifiers: [.command, .control])
                    .disabled(model.syncCalendarID == nil || model.isRestricted)
                Button("Update Prices Now") { Task { await model.updatePrices(force: true) } }
                    .keyboardShortcut("p", modifiers: [.command, .control])
                    .disabled(!model.livePricesOn || model.fetchingPrices || model.isRestricted)
                Divider()
                Button("Import from Earlier Keystone…") { model.showImport = true }
                    .disabled(model.isRestricted)
                Divider()
                Button("Export Year as CSV…") { model.exportYear(asPDF: false) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(model.isRestricted)
                Button("Export Year Summary as PDF…") { model.exportYear(asPDF: true) }
                    .disabled(model.isRestricted)
            }
            .disabled(model.isLocked)
        }

        CommandGroup(after: .pasteboard) {
            // Nothing acts on the data past the lock (S-051).
            Group {
                Divider()
                Button("Search Everything") { model.focusSearch() }
                    .keyboardShortcut("f")
                Divider()
                Button("Copy Tax Summary") { model.copyTaxSummary() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(model.sidebar != .taxes)
            }
            .disabled(model.isLocked)
        }

        CommandGroup(after: .sidebar) {
            // Nothing acts on the data past the lock (S-051).
            Group {
                Button(model.isFormOpen ? String(localized: "Hide Inspector") : String(localized: "Show Inspector")) {
                    model.toggleInspector()
                }
                .keyboardShortcut("i", modifiers: [.command, .control])
                Divider()
                Button("Previous Tab") { model.stepTab(by: -1) }
                    .keyboardShortcut("[")
                    .disabled(!model.hasTabs)
                Button("Next Tab") { model.stepTab(by: 1) }
                    .keyboardShortcut("]")
                    .disabled(!model.hasTabs)
                Button("Previous Year") { model.stepYear(by: -1) }
                    .keyboardShortcut("[", modifiers: [.command, .option])
                    .disabled(!model.hasYears)
                Button("Next Year") { model.stepYear(by: 1) }
                    .keyboardShortcut("]", modifiers: [.command, .option])
                    .disabled(!model.hasYears)
                Button(model.settings.hidesDebtNames ? String(localized: "Show Debt Names") : String(localized: "Hide Debt Names")) {
                    model.toggleDebtNames()
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                Button("Reset Card Layout") { if let page = model.currentLayoutPage { model.resetLayout(of: page) } }
                    .keyboardShortcut("0", modifiers: [.command, .control])
                    .disabled(model.currentLayoutPage.map { model.pageLayout($0).isDefault } ?? true)
                Divider()
                Menu("Show") {
                    if !model.isRestricted { Toggle("Everyone", isOn: Binding { model.personView == nil } set: { if $0 { model.show(person: nil) } })
                        .keyboardShortcut("0", modifiers: [.command, .option]) }
                    ForEach(Array(model.visible(model.members).prefix(9).enumerated()), id: \.element.id) { index, member in
                        Toggle(member.name, isOn: Binding { model.personView == member.persistentModelID } set: { if $0 { model.show(person: member) } })
                            .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command, .option])
                    }
                }
                .disabled(model.members.isEmpty)
            }
            .disabled(model.isLocked)
        }

        CommandGroup(after: .windowArrangement) {
            Divider()
            Button(model.settings.signInsOn ? String(localized: "Sign Out") : String(localized: "Lock Keystone")) { model.lock() }
                .keyboardShortcut("l")
                .disabled(!model.isLockOn || model.isLocked)
            Button("Sign In on a Phone…") { model.signInOnPhone(in: .window) }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(model.isLocked)
        }

        CommandMenu("Go") {
            // Nothing acts on the data past the lock (S-051).
            Group {
                ForEach(SidebarSection.allCases, id: \.self) { section in
                    ForEach(model.places(in: section)) { place in
                        Button(String(localized: place.title)) { model.sidebar = place }
                            .keyboardShortcut(place.shortcut)
                    }
                    if section != .home { Divider() }
                }
            }
            .disabled(model.isLocked)
        }

        CommandMenu("Item") {
            // Nothing acts on the data past the lock (S-051).
            Group {
                if !model.isRestricted, !model.isLocked {
                    Menu("Handle It") { HandleMenu(given: model) }
                    Divider()
                }
                Button("Edit") { model.editSelection() }
                    .keyboardShortcut("e")
                    .disabled(model.currentSelection.count != 1)
                Button("Change One Time…") { if let entry = model.selectedRepeatingEntry { model.changeOneTime(entry) } }
                    .disabled(model.selectedRepeatingEntry == nil)
                Button("Mark Paid") { model.markPaid(model.documentSelection.compactMap(model.document)) }
                    .keyboardShortcut("k")
                    .disabled(model.sidebar != .documents || !model.documentSelection.compactMap(model.document).contains(where: \.isOpenBill))
                Button("Delete") { model.deleteSelection() }
                    .keyboardShortcut(.delete)
                    .disabled(model.currentSelection.isEmpty)
            }
            .disabled(model.isLocked)
        }
    }
}
