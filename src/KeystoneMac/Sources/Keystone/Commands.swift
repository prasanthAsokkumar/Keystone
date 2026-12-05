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
                Button("Household Member…") { model.newMember() }
                Group {
                    Button("Medicine…") { model.newMedicine() }
                    Button("Job…") { model.newJob() }
                    Button("Sick Days…") { model.newSickLeave() }
                }
                .disabled(model.members.isEmpty)
                Button("Task") { model.newTask() }
                Button("Appointment") { model.newAppointment() }
                Button("Note") { model.newNote() }
                Button("Document…") { model.newDocument() }
                Button("Insurance…") { model.newPolicy() }
                Button("Contract…") { model.newContract() }
                Button("Important Date…") { model.newDate() }
                Button("Warranty…") { model.newWarranty() }
            }
            Button("Add Documents…") { model.pickingDocuments = true }
                .keyboardShortcut("o")
            Button("Sync with Calendar Now") { model.syncCalendar() }
                .keyboardShortcut("s", modifiers: [.command, .control])
                .disabled(model.syncCalendarID == nil)
            Divider()
            Button("Import from Earlier Keystone…") { model.showImport = true }
            Divider()
            Button("Export Year as CSV…") { model.exportYear(asPDF: false) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            Button("Export Year Summary as PDF…") { model.exportYear(asPDF: true) }
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Search Everything") { model.focusSearch() }
                .keyboardShortcut("f")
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
            Button("Previous Year") { model.stepYear(by: -1) }
                .keyboardShortcut("[", modifiers: [.command, .option])
                .disabled(!model.hasYears)
            Button("Next Year") { model.stepYear(by: 1) }
                .keyboardShortcut("]", modifiers: [.command, .option])
                .disabled(!model.hasYears)
            Divider()
            Menu("Show") {
                Toggle("Everyone", isOn: Binding { model.personView == nil } set: { if $0 { model.show(person: nil) } })
                    .keyboardShortcut("0", modifiers: [.command, .option])
                ForEach(Array(model.members.prefix(9).enumerated()), id: \.element.id) { index, member in
                    Toggle(member.name, isOn: Binding { model.personView == member.persistentModelID } set: { if $0 { model.show(person: member) } })
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command, .option])
                }
            }
            .disabled(model.members.isEmpty)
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
            Button("Change One Time…") { if let entry = model.selectedRepeatingEntry { model.changeOneTime(entry) } }
                .disabled(model.selectedRepeatingEntry == nil)
            Button("Mark Paid") { model.markPaid(model.documentSelection.compactMap(model.document)) }
                .keyboardShortcut("k")
                .disabled(model.sidebar != .documents || !model.documentSelection.compactMap(model.document).contains(where: \.isOpenBill))
            Button("Delete") { model.deleteSelection() }
                .keyboardShortcut(.delete)
                .disabled(model.currentSelection.isEmpty)
        }
    }
}
