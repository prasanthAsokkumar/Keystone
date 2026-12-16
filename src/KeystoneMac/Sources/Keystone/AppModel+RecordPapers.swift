import Foundation
import KeystoneKit
import SwiftData

/// Contracts, IDs and receipts put to work (S-065): filing one opens the Contracts & Dates form, filled in from the
/// paper, to check and save. A contract or date the household already has is opened for editing instead.
extension AppModel {
    /// The form of a contract, important date or warranty, filled in from a paper. `editing` is set when the household
    /// already has it. Nil for insurance, which `savePolicy` handles.
    func recordDraft(for document: Document, record: PaperRecord) -> RecordDraft? {
        recordDraft(record, name: document.sender.isEmpty ? document.title : document.sender, title: document.title,
                    member: document.member, date: document.date, amount: document.amount, receipt: document.persistentModelID)
    }

    func recordDraft(_ record: PaperRecord, name: String, title: String, member: Member?, date: Day, amount: Decimal?,
                     receipt: PersistentIdentifier?) -> RecordDraft? {
        switch record.kind {
        case .contract:
            let kind = RecordPapers.contractKind(record.subkind)
            let existing = contracts.first { contract in
                mayRead(contract.member) && InsurancePapers.names(name, insurer: contract.provider) && (kind == nil || contract.kind == kind)
            }
            var draft = existing.map(ContractDraft.init(contract:)) ?? ContractDraft(kind: kind ?? .other)
            if existing == nil {
                draft.provider = name
                draft.member = member?.persistentModelID
            }
            if let cost = record.cost, cost > 0 { draft.costText = Money.number(cost) }
            if let frequency = record.frequency, frequency.isRecurring { draft.costRecurrence = frequency }
            if let end = record.endDate {
                draft.hasTermEnd = true
                draft.termEnd = end.date()
            }
            if let notice = record.noticeMonths, notice > 0 { draft.noticeMonths = notice }
            if !record.reference.isEmpty { draft.customerNumber = record.reference }
            // The optional fields open when the paper filled one in.
            draft.moreOpen = draft.moreOpen || !draft.customerNumber.isEmpty
            return .contract(draft)
        case .date:
            let kind = RecordPapers.dateKind(record.subkind) ?? .other
            let existing = kind == .other ? nil : importantDates.first { $0.kind == kind && $0.member == member }
            var draft = existing.map(DateDraft.init(date:)) ?? DateDraft(kind: kind)
            if existing == nil {
                draft.member = member?.persistentModelID
                if kind == .other { draft.title = title }
            }
            if let end = record.endDate { draft.date = end.date() }
            return .date(draft)
        case .warranty:
            var draft = WarrantyDraft()
            draft.receipt = receipt
            draft.item = record.item.isEmpty ? title : record.item
            draft.store = name == title ? "" : name
            draft.purchased = date.date()
            draft.priceText = (record.cost.flatMap { $0 > 0 ? $0 : nil } ?? amount).map { Money.number($0) } ?? ""
            draft.member = member?.persistentModelID
            return .warranty(draft)
        case .insurance:
            return nil
        }
    }

    /// Opens the filled-in form for a look before saving. Returns whether there was one.
    @discardableResult
    func offerRecord(for document: Document, record: PaperRecord) -> Bool {
        guard let draft = recordDraft(for: document, record: record) else { return false }
        closeForms()
        switch draft {
        case .contract(let draft): contractForm = draft; show(.contracts)
        case .date(let draft): dateForm = draft; show(.dates)
        case .warranty(let draft): warrantyForm = draft; show(.warranties)
        }
        notice = Notice(text: String(localized: "Filled in from “\(document.title)”. Check it and save, or cancel."))
        return true
    }

    /// Saves it without opening a form (S-068). Returns how to undo it: the record as it was, or gone if it is new.
    func saveRecord(_ draft: RecordDraft) -> (AppModel) -> Void {
        switch draft {
        case .contract(let draft):
            let before = contract(draft.editing).map(ContractDraft.init(contract:))
            let id = store(draft).persistentModelID
            return { model in
                guard let contract = model.contract(id) else { return }
                if let before { _ = model.store(before) } else { model.context.delete(contract) }
            }
        case .date(let draft):
            let before = importantDate(draft.editing).map(DateDraft.init(date:))
            let id = store(draft).persistentModelID
            return { model in
                guard let date = model.importantDate(id) else { return }
                if let before { _ = model.store(before) } else { model.context.delete(date) }
            }
        case .warranty(let draft):
            let id = store(draft).persistentModelID
            return { model in if let warranty = model.warranty(id) { model.context.delete(warranty) } }
        }
    }
}

enum RecordDraft: Equatable {
    case contract(ContractDraft), date(DateDraft), warranty(WarrantyDraft)

    /// The household already has it, so saving updates it.
    var isUpdate: Bool {
        switch self {
        case .contract(let draft): draft.editing != nil
        case .date(let draft): draft.editing != nil
        case .warranty: false
        }
    }
    var isValid: Bool {
        switch self {
        case .contract(let draft): draft.isValid
        case .date(let draft): draft.isValid
        case .warranty(let draft): draft.isValid
        }
    }
}
