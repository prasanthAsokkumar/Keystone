import Foundation
import SwiftData
import KeystoneKit

/// Something to buy (S-087). The list belongs to the whole household: every member sees it whole and may add, change,
/// tick and delete on it, on the Mac and on their phone.
@Model
final class ShoppingItem {
    var name: String = ""
    /// A `ShoppingGroup`.
    var groupName: String = ShoppingGroup.other.rawValue
    /// About what it costs, for the bigger things.
    var price: Decimal?
    var notes: String = ""
    /// Who put it on the list, as a name: it stays right when the member is gone. "" when nobody was signed in.
    var addedBy: String = ""
    var boughtOn: Day?
    var createdAt: Date = Date.now

    init(name: String, group: ShoppingGroup) {
        self.name = name
        groupName = group.rawValue
    }

    var group: ShoppingGroup {
        get { ShoppingGroup(rawValue: groupName) ?? .other }
        set { groupName = newValue.rawValue }
    }
    var isBought: Bool { boughtOn != nil }
}

/// What the form of an item holds while someone types.
struct ShoppingDraft: Equatable {
    var name = ""
    var group = ShoppingGroup.other
    var priceText = ""
    var notes = ""

    init(_ item: ShoppingItem) {
        name = item.name
        group = item.group
        priceText = item.price.map(\.nonZeroText) ?? ""
        notes = item.notes
    }

    var price: Decimal? { Money.parse(priceText).flatMap { $0 > 0 ? $0 : nil } }
    var priceError: String? {
        !priceText.trimmingCharacters(in: .whitespaces).isEmpty && price == nil ? String(localized: "Enter an amount, like 1’890.") : nil
    }
    var isValid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && priceError == nil }
}

extension AppModel {
    var shoppingItems: [ShoppingItem] { fetch(ShoppingItem.self) }

    func shoppingItem(_ id: PersistentIdentifier?) -> ShoppingItem? { live(id) }

    /// Open items in the order they were added, then the bought ones, the latest first.
    nonisolated static func ordered(_ items: [ShoppingItem]) -> [ShoppingItem] {
        items.filter { !$0.isBought }.sorted { $0.createdAt < $1.createdAt }
            + items.filter(\.isBought).sorted { ($0.boughtOn!, $0.createdAt) > ($1.boughtOn!, $1.createdAt) }
    }

    /// File ▸ New ▸ Shopping Item: the list with the cursor in the field above it.
    func newShoppingItem() {
        closeForms()
        sidebar = .shopping
        wantsShoppingFocus = true
    }

    /// Puts something on the list, for the Mac and the phones alike. What is already on it stays there once, with what is new filled
    /// in. Without a group it goes where the same thing was last time, else where its words say. Doesn't save.
    @discardableResult
    func want(_ name: String, group: ShoppingGroup? = nil, price: Decimal? = nil, notes: String = "", addedBy: String) -> ShoppingItem {
        let same = shoppingItems.filter { Shopping.key($0.name) == Shopping.key(name) }
        if let open = same.first(where: { !$0.isBought }) {
            if let group { open.group = group }
            if let price { open.price = price }
            if open.notes.isEmpty { open.notes = notes }
            return open
        }
        let item = ShoppingItem(name: name, group: group ?? same.max { $0.createdAt < $1.createdAt }?.group ?? ShoppingGroup.guess(name))
        context.insert(item)
        item.price = price
        item.notes = notes
        item.addedBy = addedBy
        return item
    }

    /// Adds what is typed above the list and empties the field for the next one; the group stays.
    @discardableResult
    func addShoppingItem() -> ShoppingItem? {
        let name = shoppingText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let known = Set(shoppingItems.filter { !$0.isBought }.map(\.persistentModelID))
        let item = want(name, group: shoppingGroup, addedBy: member(memberSession)?.name ?? "")
        save()
        shoppingText = ""
        highlighted = item.persistentModelID
        if known.contains(item.persistentModelID) { notice = Notice(text: String(localized: "“\(item.name)” is already on the list")) }
        return item
    }

    func save(_ draft: ShoppingDraft, to item: ShoppingItem) {
        guard draft.isValid else { return }
        item.name = draft.name.trimmingCharacters(in: .whitespaces)
        item.group = draft.group
        item.price = draft.price
        item.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
    }

    /// Ticks an item as bought, or puts it back on the list.
    func toggle(_ item: ShoppingItem, today: Day = .today) {
        let id = item.persistentModelID, old = item.boughtOn
        item.boughtOn = old == nil ? today : nil
        save()
        registerUndo(old == nil ? String(localized: "Mark Bought") : String(localized: "Put Back on the List"),
                     notice: old == nil ? String(localized: "Bought: “\(item.name)”") : String(localized: "“\(item.name)” is on the list again")) { model in
            model.shoppingItem(id)?.boughtOn = old
            model.save()
            model.notice = nil
        }
    }

    func delete(_ item: ShoppingItem) {
        remove([item], named: String(localized: "Delete Shopping Item"), notice: String(localized: "Deleted “\(item.name)”"))
    }

    func removeBoughtItems() {
        let bought = shoppingItems.filter(\.isBought)
        guard !bought.isEmpty else { return }
        remove(bought, named: String(localized: "Remove Bought Items"), notice: String(localized: "Removed what is bought from the list"))
    }

    private func remove(_ items: [ShoppingItem], named name: String, notice: String) {
        let copies = items.map { ($0.name, $0.group, $0.price, $0.notes, $0.addedBy, $0.boughtOn, $0.createdAt) }
        items.forEach(context.delete)
        save()
        registerUndo(name, notice: notice) { model in
            for copy in copies {
                let item = ShoppingItem(name: copy.0, group: copy.1)
                model.context.insert(item)
                (item.price, item.notes, item.addedBy, item.boughtOn, item.createdAt) = (copy.2, copy.3, copy.4, copy.5, copy.6)
            }
            model.save()
            model.notice = nil
        }
    }
}
