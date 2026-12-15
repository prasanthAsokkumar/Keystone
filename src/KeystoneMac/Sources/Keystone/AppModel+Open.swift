import Foundation
import SwiftData
import KeystoneKit

/// Something Keystone can show: its place, and its form when it has one. The Overview's rows and search's results
/// (and later the widget) open things through it.
enum ItemLink: Equatable {
    case document(PersistentIdentifier), bills, inbox
    case entry(PersistentIdentifier), task(PersistentIdentifier), tasks, appointment(PersistentIdentifier)
    case policy(PersistentIdentifier), contract(PersistentIdentifier), date(PersistentIdentifier)
    case warranty(PersistentIdentifier), debt(PersistentIdentifier), asset(PersistentIdentifier)
    case member(PersistentIdentifier), medicine(PersistentIdentifier), sickLeave(PersistentIdentifier)
    case note(PersistentIdentifier), handled(PersistentIdentifier)
}

extension AppModel {
    /// Goes to the thing's place and opens its form.
    func open(_ link: ItemLink) {
        closeForms()
        switch link {
        case .document(let id):
            sidebar = .documents
            if let document: Document = live(id) { edit(document) }
        case .bills:
            sidebar = .documents
        case .inbox:
            sidebar = .documents
            fileInbox()
        case .task(let id):
            show(.tasks)
            if let task = task(id) { edit(task) }
        case .tasks:
            taskFilter = .toDo
            show(.tasks)
        case .appointment(let id):
            show(.appointments)
            if let appointment = appointment(id) { edit(appointment) }
        case .policy(let id):
            sidebar = .insurance
            if let policy: InsurancePolicy = live(id) { edit(policy) }
        case .contract(let id):
            show(.contracts)
            if let contract: Contract = live(id) { edit(contract) }
        case .date(let id):
            show(.dates)
            if let date: ImportantDate = live(id) { edit(date) }
        case .warranty(let id):
            show(.warranties)
            if let warranty: Warranty = live(id) { edit(warranty) }
        case .medicine(let id):
            guard let medicine: Medicine = live(id) else { return }
            householdMember = medicine.member?.persistentModelID
            sidebar = .household
            edit(medicine)
        case .sickLeave(let id):
            guard let leave: SickLeave = live(id) else { return }
            householdMember = leave.member?.persistentModelID
            sidebar = .household
            edit(leave)
        case .entry(let id):
            guard let entry = entry(id) else { return }
            sidebar = .transactions
            transactionsTab = .of(kind: entry.kind, recurrence: entry.recurrence)
            selection = [id]
            edit(entry)
        case .note(let id):
            noteSearch = ""
            noteProject = nil
            sidebar = .notes
            noteSelection = id
        case .handled(let id):
            show(.cases)
            if let handled = handledCase(id) { open(handled) }
        case .member(let id):
            householdMember = id
            sidebar = .household
        case .debt(let id):
            show(.debts)
            if let debt: Debt = live(id) { edit(debt) }
        case .asset(let id):
            show(.assets)
            if let asset: Asset = live(id) { edit(asset) }
        }
    }
}
