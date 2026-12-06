import Foundation
import KeystoneKit
import SwiftData

/// Contracts, IDs and receipts put to work (S-065): filing one opens the Contracts & Dates form, filled in from the
/// paper, to check and save. A contract or date the household already has is opened for editing instead.
extension AppModel {
    /// Opens the filled-in form for a paper's record; false when it isn't a contract, date or warranty.
    @discardableResult
    func offerRecord(for document: Document, record: PaperRecord) -> Bool {
        let name = document.sender.isEmpty ? document.title : document.sender
        switch record.kind {
        case .contract:
            let kind = RecordPapers.contractKind(record.subkind)
            let existing = contracts.first { contract in
                InsurancePapers.names(name, insurer: contract.provider) && (kind == nil || contract.kind == kind)
            }
            if let existing { edit(existing) } else { newContract(kind: kind ?? .other) }
            guard var draft = contractForm else { return false }
            if existing == nil {
                draft.provider = name
                draft.member = document.member?.persistentModelID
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
            contractForm = draft
        case .date:
            let kind = RecordPapers.dateKind(record.subkind) ?? .other
            let existing = kind == .other ? nil : importantDates.first { $0.kind == kind && $0.member == document.member }
            if let existing { edit(existing) } else { newDate(kind: kind) }
            guard var draft = dateForm else { return false }
            if existing == nil {
                draft.member = document.member?.persistentModelID
                if kind == .other { draft.title = document.title }
            }
            if let end = record.endDate { draft.date = end.date() }
            dateForm = draft
        case .warranty:
            newWarranty(receipt: document)
            guard var draft = warrantyForm else { return false }
            if !record.item.isEmpty { draft.item = record.item }
            if let cost = record.cost, cost > 0 { draft.priceText = Money.number(cost) }
            warrantyForm = draft
        case .insurance:
            return false
        }
        notice = Notice(text: String(localized: "Filled in from “\(document.title)”. Check it and save, or cancel."))
        return true
    }
}
