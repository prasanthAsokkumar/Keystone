import Foundation
import SwiftData
import KeystoneKit

/// What the warranty form holds while someone types (S-022).
struct WarrantyDraft: Equatable {
    var editing: PersistentIdentifier?
    var item = ""
    var store = ""
    var purchased = Date.now
    var priceText = ""
    var months = WarrantyTerm.defaultMonths
    var member: PersistentIdentifier?
    var receipt: PersistentIdentifier?
    var notes = ""
    var showErrors = false

    var price: Decimal? { Money.parse(priceText) }
    var itemError: String? { item.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter what you bought.") : nil }
    var priceError: String? {
        priceText.trimmingCharacters(in: .whitespaces).isEmpty || (price ?? -1) >= 0 ? nil : String(localized: "Enter the price, or leave it empty.")
    }
    var isValid: Bool { itemError == nil && priceError == nil }
    var until: Day { WarrantyTerm.until(purchased: Day(purchased), months: months) }

    init() {}

    init(warranty: Warranty) {
        editing = warranty.persistentModelID
        item = warranty.item
        store = warranty.store
        purchased = warranty.purchased.date()
        priceText = warranty.price == 0 ? "" : Money.number(warranty.price)
        months = warranty.months
        member = warranty.member?.persistentModelID
        receipt = warranty.receipt?.persistentModelID
        notes = warranty.notes
    }
}

extension AppModel {
    var warranties: [Warranty] { fetch(Warranty.self).sorted { $0.until < $1.until } }

    func warranty(_ id: PersistentIdentifier?) -> Warranty? { live(id) }

    /// Opens the form; from a filed receipt, with what it already says.
    func newWarranty(receipt: Document? = nil) {
        closeForms()
        var draft = WarrantyDraft()
        if let receipt {
            draft.receipt = receipt.persistentModelID
            draft.item = receipt.title
            draft.store = receipt.sender
            draft.purchased = receipt.date.date()
            draft.priceText = receipt.amount.map { Money.number($0) } ?? ""
            draft.member = receipt.member?.persistentModelID
        }
        warrantyForm = draft
        show(.warranties)
    }

    func edit(_ warranty: Warranty) {
        closeForms()
        warrantyForm = WarrantyDraft(warranty: warranty)
    }

    @discardableResult
    func saveWarrantyForm() -> Warranty? {
        guard var draft = warrantyForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            warrantyForm = draft
            return nil
        }
        let warranty = store(draft)
        show(.warranties)
        highlighted = warranty.persistentModelID
        warrantyForm = nil
        return warranty
    }

    func store(_ draft: WarrantyDraft) -> Warranty {
        let warranty = warranty(draft.editing) ?? {
            let created = Warranty(item: "", purchased: Day(draft.purchased))
            context.insert(created)
            return created
        }()
        warranty.item = draft.item.trimmingCharacters(in: .whitespaces)
        warranty.store = draft.store.trimmingCharacters(in: .whitespaces)
        warranty.purchased = Day(draft.purchased)
        warranty.price = draft.price ?? 0
        warranty.months = draft.months
        warranty.member = member(draft.member)
        warranty.receipt = document(draft.receipt)
        warranty.notes = draft.notes
        save()
        return warranty
    }

    func delete(_ warranties: [Warranty]) {
        guard !warranties.isEmpty else { return }
        let copies = warranties.map { ($0.item, $0.store, $0.purchased, $0.price, $0.months, $0.member, $0.receipt, $0.notes, $0.createdAt) }
        if let editing = warrantyForm?.editing, warranties.contains(where: { $0.persistentModelID == editing }) { warrantyForm = nil }
        warranties.forEach(context.delete)
        save()
        let text = warranties.count == 1 ? String(localized: "Deleted “\(warranties[0].item)”") : String(localized: "Deleted \(warranties.count) warranties")
        registerUndo(String(localized: "Delete Warranty"), notice: text) { model in
            for c in copies {
                let w = Warranty(item: c.0, purchased: c.2)
                w.store = c.1; w.price = c.3; w.months = c.4; w.member = c.5; w.receipt = c.6; w.notes = c.7; w.createdAt = c.8
                model.context.insert(w)
            }
            model.save()
            model.notice = nil
        }
    }
}
