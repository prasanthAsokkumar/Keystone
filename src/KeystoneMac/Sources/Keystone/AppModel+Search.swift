import Foundation
import SwiftData
import KeystoneKit

/// Search everything (S-046): ⌘F, type, and the page gives way to results from every area; Enter opens the first.
/// Household-wide like the reminders: a search for a name should find it whoever the page shows. A member signed in
/// finds only their own things (S-071).
extension AppModel {
    var isSearching: Bool { !Search.words(searchText).isEmpty }

    /// Everything search can find, worded for the results list.
    func searchItems() -> [SearchItem<ItemLink>] {
        var items: [SearchItem<ItemLink>] = []
        func joined(_ parts: [String?]) -> String { parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }

        for member in visible(members) {
            items.append(SearchItem(kind: .member, title: member.name, detail: member.birthDate.map { Formats.date($0) } ?? "",
                                    fields: [member.phone, member.email, member.familyDoctor], target: .member(member.persistentModelID)))
        }
        for entry in fetch(Entry.self) where mayRead(entry.member) {
            let amount = entry.kind == .income ? Money.signed(entry.amount, cents: true)
                : entry.kind == .expense ? Money.signed(-entry.amount, cents: true) : Money.text(entry.amount, cents: true)
            items.append(SearchItem(kind: .entry, title: entry.summary, detail: joined([Formats.date(entry.date), amount, entry.member?.name]),
                                    fields: [entry.category], date: entry.date,
                                    target: .entry(entry.persistentModelID)))
        }
        for document in fetch(Document.self) where mayRead(document.member) {
            items.append(SearchItem(kind: .document, title: document.title,
                                    detail: joined([document.sender, Formats.date(document.date)]),
                                    fields: [document.notes, document.text, document.member?.name ?? ""], date: document.date,
                                    target: .document(document.persistentModelID)))
        }
        for policy in policies where mayRead(policy.member) {
            items.append(SearchItem(kind: .policy, title: joined([policy.insurer, String(localized: policy.kind.title)]),
                                    detail: joined([policy.member?.name, policy.policyNumber]),
                                    fields: [policy.notes], target: .policy(policy.persistentModelID)))
        }
        for contract in contracts where mayRead(contract.member) {
            items.append(SearchItem(kind: .contract, title: joined([contract.provider, String(localized: contract.kind.title)]),
                                    detail: joined([contract.member?.name, contract.customerNumber]),
                                    fields: [contract.notes], target: .contract(contract.persistentModelID)))
        }
        for handled in handledCases where !isRestricted {
            items.append(SearchItem(kind: .handled, title: joined([handled.recipient, handled.kind.title]),
                                    detail: handled.stageText(today: .today), fields: [handled.subject, handled.reference, handled.details],
                                    date: handled.sentOn, target: .handled(handled.persistentModelID)))
        }
        for date in importantDates where mayRead(date.member) {
            items.append(SearchItem(kind: .date, title: date.title, detail: joined([Formats.date(date.date), date.member?.name]),
                                    fields: [date.notes], target: .date(date.persistentModelID)))
        }
        for warranty in warranties where mayRead(warranty.member) {
            items.append(SearchItem(kind: .warranty, title: warranty.item,
                                    detail: joined([warranty.store, String(localized: "until \(Formats.date(warranty.until))")]),
                                    fields: [warranty.notes], date: warranty.purchased, target: .warranty(warranty.persistentModelID)))
        }
        for debt in fetch(Debt.self) where mayRead(debt.member) {
            items.append(SearchItem(kind: .debt, title: shownName(of: debt), detail: joined([Money.text(debt.balance), debt.member?.name]),
                                    fields: settings.hidesDebtNames ? [] : [debt.notes], target: .debt(debt.persistentModelID)))
        }
        for asset in fetch(Asset.self) where mayRead(asset.member) {
            items.append(SearchItem(kind: .asset, title: asset.name, detail: joined([String(localized: asset.kind.title), asset.institution]),
                                    fields: [asset.symbol, asset.notes], target: .asset(asset.persistentModelID)))
        }
        for task in fetch(TaskItem.self) where mayRead(task.member) {
            items.append(SearchItem(kind: .task, title: task.title,
                                    detail: joined([task.due.map { Formats.date($0) }, task.member?.name,
                                                    task.isDone ? String(localized: "Done") : nil]),
                                    fields: [task.notes], date: task.due, target: .task(task.persistentModelID)))
        }
        for appointment in fetch(Appointment.self) where mayRead(appointment.member) {
            items.append(SearchItem(kind: .appointment, title: appointment.title,
                                    detail: joined([appointment.whenText, appointment.place]),
                                    fields: [appointment.notes, appointment.member?.name ?? ""], date: Day(appointment.start),
                                    target: .appointment(appointment.persistentModelID)))
        }
        for item in shoppingItems {
            items.append(SearchItem(kind: .shopping, title: item.name,
                                    detail: joined([String(localized: item.group.title), item.boughtOn.map { String(localized: "Bought \(Formats.date($0))") }]),
                                    fields: [item.notes], date: item.boughtOn, target: .shopping(item.persistentModelID)))
        }
        for note in fetch(Note.self) where !isRestricted {
            items.append(SearchItem(kind: .note, title: note.shownTitle, detail: joined([note.project, Formats.date(Day(note.updatedAt))]),
                                    fields: [note.body], date: Day(note.updatedAt), target: .note(note.persistentModelID)))
        }
        return items
    }

    func searchResults() -> [SearchItem<ItemLink>] {
        isSearching && !isLocked ? Search.results(searchItems(), query: searchText) : []
    }

    /// Opens a result and leaves search, so its page shows with the item's form.
    func open(_ result: SearchItem<ItemLink>) {
        clearSearch()
        open(result.target)
    }

    /// Return in the search field.
    func openFirstResult() {
        if let first = searchResults().first { open(first) }
    }

    /// Escape in the search field.
    func clearSearch() {
        searchText = ""
    }

    /// Edit ▸ Find (⌘F).
    func focusSearch() {
        searchFocus += 1
    }
}

extension SearchKind {
    var title: String {
        switch self {
        case .member: String(localized: "Member")
        case .entry: String(localized: "Entry")
        case .document: String(localized: "Document")
        case .handled: String(localized: "Case")
        case .policy: String(localized: "Insurance")
        case .contract: String(localized: "Contract")
        case .date: String(localized: "Date")
        case .warranty: String(localized: "Warranty")
        case .debt: String(localized: "Debt")
        case .asset: String(localized: "Asset")
        case .task: String(localized: "Task")
        case .appointment: String(localized: "Appointment")
        case .shopping: String(localized: "Shopping")
        case .note: String(localized: "Note")
        }
    }

    var symbol: String {
        switch self {
        case .member: "person"
        case .entry: "arrow.left.arrow.right"
        case .document: "doc.text"
        case .handled: "envelope"
        case .policy: "umbrella"
        case .contract: "signature"
        case .date: "calendar.badge.clock"
        case .warranty: "checkmark.shield"
        case .debt: "creditcard"
        case .asset: "chart.line.uptrend.xyaxis"
        case .shopping: "cart"
        case .task: "checkmark.circle"
        case .appointment: "calendar"
        case .note: "note.text"
        }
    }
}
