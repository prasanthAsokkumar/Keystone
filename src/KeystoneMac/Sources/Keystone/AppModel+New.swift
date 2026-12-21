import Foundation
import KeystoneKit

/// File ▸ New (S-047): one way in to every form, and ⇧⌘N for the current place's main thing.
extension AppModel {
    /// The main thing of the place shown now.
    var mainNewThing: NewThing {
        let place = sidebar ?? .overview
        return NewThing.main(place: place.rawValue, tab: tab(of: place)?.rawValue)
    }

    /// The pension account a new statement goes to: the person view's member's first, else the first.
    var statementAccount: PensionAccount? {
        let all = pensionAccounts
        return all.first { personView != nil && $0.member?.persistentModelID == personView } ?? (isRestricted ? nil : all.first)
    }

    func canCreate(_ thing: NewThing) -> Bool {
        guard !isRestricted || thing.isOpenToMembers else { return false }
        return switch thing {
        case .transfer: accounts.count >= 2
        case .medicine, .job: !members.isEmpty
        case .pensionStatement: statementAccount != nil
        default: true
        }
    }

    func create(_ thing: NewThing) {
        guard canCreate(thing) else { return }
        clearSearch()
        switch thing {
        case .expense: newEntry(kind: .expense)
        case .income: newEntry(kind: .income)
        case .transfer: newEntry(kind: .transfer)
        case .account: newAccount()
        case .debt: newDebt()
        case .asset: newAsset()
        case .pensionAccount: newPensionAccount()
        case .pensionStatement:
            guard let account = statementAccount else { return }
            show(.pensionAccounts)
            newStatement(for: account)
        case .goal: newGoal()
        case .member: newMember()
        case .medicine: newMedicine()
        case .job: newJob()
        case .task: newTask()
        case .appointment: newAppointment()
        case .shopping: newShoppingItem()
        case .note: newNote()
        case .document: newDocument()
        case .policy: newPolicy()
        case .contract: newContract()
        case .date: newDate()
        case .warranty: newWarranty()
        }
    }
}

extension NewThing {
    /// The File ▸ New item; "…" where a form asks for more before it's added.
    var menuTitle: String {
        switch self {
        case .expense: String(localized: "Expense")
        case .income: String(localized: "Income")
        case .transfer: String(localized: "Transfer")
        case .account: String(localized: "Account…")
        case .debt: String(localized: "Debt…")
        case .asset: String(localized: "Asset…")
        case .pensionAccount: String(localized: "Pension Account…")
        case .pensionStatement: String(localized: "Pension Statement…")
        case .goal: String(localized: "Savings Goal…")
        case .member: String(localized: "Household Member…")
        case .medicine: String(localized: "Medicine…")
        case .job: String(localized: "Job…")
        case .task: String(localized: "Task")
        case .appointment: String(localized: "Appointment")
        case .shopping: String(localized: "Shopping Item")
        case .note: String(localized: "Note")
        case .document: String(localized: "Document…")
        case .policy: String(localized: "Insurance…")
        case .contract: String(localized: "Contract…")
        case .date: String(localized: "Important Date…")
        case .warranty: String(localized: "Warranty…")
        }
    }

    /// ⇧⌘N's item: "New Document…".
    var newTitle: String { String(localized: "New \(menuTitle)") }

    /// File ▸ New's groups, split by dividers: money, retirement and plans, the household, the agenda, paperwork.
    static let menuGroups: [[NewThing]] = [
        [.expense, .income, .transfer],
        [.account, .debt, .asset, .goal],
        [.pensionAccount, .pensionStatement],
        [.member, .medicine, .job],
        [.task, .appointment, .shopping, .note],
        [.document, .policy, .contract, .date, .warranty],
    ]
}
