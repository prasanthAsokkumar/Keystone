import Foundation
import KeystoneKit
import SwiftData

/// Insurance papers put to work (S-061): a filed policy or premium letter adds or updates its policy under Insurance,
/// with the premium as a repeating expense from the new term on. One notice says what was done and undoes all of it.
extension AppModel {
    /// After filing: a paper the AI read as insurance, or (without the AI) one filed as a policy, saves its policy.
    /// A contract, ID or receipt opens its Contracts & Dates form instead (S-065); without the AI, one filed as a contract.
    func followUp(_ document: Document, record: PaperRecord?) {
        if let other = record ?? (document.kind == .contract ? PaperRecord(kind: .contract) : nil), other.kind != .insurance {
            offerRecord(for: document, record: other)
            return
        }
        let insurance = record?.kind == .insurance ? record : (record == nil && document.kind == .policy ? PaperRecord(kind: .insurance) : nil)
        guard let insurance else { return }
        let saved = savePolicy(from: document, record: insurance)
        sidebar = .insurance
        highlighted = saved.policy.persistentModelID
        registerUndo(String(localized: "Save Policy"), notice: saved.text) { model in
            saved.undo(model)
            model.save()
        }
    }

    /// The policy a paper is about: the same policy number, or else the same insurer, kind and member.
    func matchingPolicy(for document: Document, record: PaperRecord) -> InsurancePolicy? {
        let kind = InsurancePapers.kind(record.subkind)
        let name = document.sender.isEmpty ? document.title : document.sender
        return policies.first { policy in
            guard mayRead(policy.member) else { return false }
            guard InsurancePapers.names(name, insurer: policy.insurer) || InsurancePapers.names(policy.insurer, insurer: name) else { return false }
            if !record.reference.isEmpty, !policy.policyNumber.isEmpty {
                return InsurancePapers.sameNumber(record.reference, policy.policyNumber)
            }
            return (kind == nil || policy.kind == kind) && policy.member == document.member
        }
    }

    /// Adds or updates the policy, with its premium. Returns the policy, what was done, and how to undo it.
    func savePolicy(from document: Document, record: PaperRecord, today: Day = .today)
        -> (policy: InsurancePolicy, text: String, undo: (AppModel) -> Void) {
        let existing = matchingPolicy(for: document, record: record)
        let before = existing.map(PolicySnapshot.init)
        let policy = existing ?? {
            let created = InsurancePolicy(insurer: document.sender.isEmpty ? document.title : document.sender, kind: .other)
            created.member = document.member
            created.order = (policies.map(\.order).max() ?? -1) + 1
            context.insert(created)
            return created
        }()
        let kind = InsurancePapers.kind(record.subkind) ?? existing?.kind ?? .other
        policy.kind = kind
        if !record.reference.isEmpty { policy.policyNumber = record.reference }
        if let cost = record.cost { policy.premium = cost }
        if let frequency = record.frequency, frequency.isRecurring { policy.premiumRecurrence = frequency }
        // Basic health insurance always runs to the end of the year.
        policy.termEnd = record.endDate ?? policy.termEnd ?? (kind == .healthBasic ? Day(today.year, 12, 31) : nil)
        if let notice = record.noticeMonths { policy.noticeMonths = notice } else if existing == nil { policy.noticeMonths = kind.defaultNoticeMonths }
        policy.paper = document

        // The premium: already there, changed from the new term on, or added.
        let current = premiumEntry(of: policy, before: before)
        let start = InsurancePapers.premiumStart(policy.premiumRecurrence, termEnd: policy.termEnd, today: today)
        var added: Entry?, stopped: (entry: Entry, end: Day?)?
        let premiumText: String
        if policy.premium <= 0 {
            premiumText = String(localized: "add its premium there")
        } else if let current, current.amount == policy.premium, current.recurrence == policy.premiumRecurrence {
            premiumText = String(localized: "premium already in your expenses")
            policy.premiumEntry = current
        } else {
            if let current {
                stopped = (current, current.endDate)
                current.endDate = start.adding(days: -1)
            }
            let entry = Entry(summary: current?.summary ?? String(localized: "\(policy.insurer) \(String(localized: kind.title))"),
                              category: current?.category ?? kind.category, amount: policy.premium, kind: .expense,
                              recurrence: policy.premiumRecurrence, date: start, account: current?.account, member: policy.member)
            context.insert(entry)
            policy.premiumEntry = entry
            added = entry
            let every = policy.premiumRecurrence.everyText
            premiumText = current == nil
                ? String(localized: "premium \(Money.exact(policy.premium))\(every) in your expenses from \(Formats.date(start))")
                : String(localized: "new premium \(Money.exact(policy.premium))\(every) in your expenses from \(Formats.date(start))")
        }
        // The paper is one of the insurance papers from now on.
        let section = document.section
        if !document.isInsurancePaper { document.section = .insurance }

        let what = existing == nil ? String(localized: "Added \(policy.insurer) to Insurance") : String(localized: "Updated \(policy.insurer) in Insurance")
        let text = "\(what) · \(premiumText)"
        save()
        // By identifier: any of them may be deleted before this is undone.
        let ids = (policy: policy.persistentModelID, added: added?.persistentModelID, document: document.persistentModelID)
        let ended = stopped.map { (id: $0.entry.persistentModelID, end: $0.end) }
        let undo: (AppModel) -> Void = { model in
            let policy = model.policy(ids.policy)
            if let added: Entry = model.live(ids.added) {
                if policy?.premiumEntry == added { policy?.premiumEntry = nil }
                model.context.delete(added)
            }
            if let ended, let entry: Entry = model.live(ended.id) { entry.endDate = ended.end }
            if let policy { if let before { before.restore(policy) } else { model.context.delete(policy) } }
            model.document(ids.document)?.section = section
        }
        return (policy, text, undo)
    }

    /// The repeating expense that pays a policy: its own, else a running insurance expense naming the insurer, else one
    /// with the premium the policy had (the same payment under another name).
    private func premiumEntry(of policy: InsurancePolicy, before: PolicySnapshot?) -> Entry? {
        let today = Day.today
        if let own = policy.premiumEntry, (own.endDate ?? today) >= today { return own }
        let running = fetch(Entry.self).filter { mayRead($0.member) && $0.kind == .expense && $0.recurrence.isRecurring
            && ($0.category == "Health insurance" || $0.category == "Other insurance") && ($0.endDate ?? today) >= today }
            .sorted { $0.date > $1.date }
        return running.first { InsurancePapers.names($0.summary, insurer: policy.insurer) }
            ?? running.first { $0.member == policy.member && $0.amount == (before?.premium ?? policy.premium)
                && $0.recurrence == (before?.premiumRecurrence ?? policy.premiumRecurrence) }
    }
}

/// A policy's values before a paper changed them, for Undo.
private struct PolicySnapshot {
    let kind: InsuranceKind
    let policyNumber: String
    let premium: Decimal
    let premiumRecurrence: Recurrence
    let termEnd: Day?
    let noticeMonths: Int
    let premiumEntry: Entry?
    let paper: Document?

    init(_ policy: InsurancePolicy) {
        kind = policy.kind
        policyNumber = policy.policyNumber
        premium = policy.premium
        premiumRecurrence = policy.premiumRecurrence
        termEnd = policy.termEnd
        noticeMonths = policy.noticeMonths
        premiumEntry = policy.premiumEntry
        paper = policy.paper
    }

    func restore(_ policy: InsurancePolicy) {
        policy.kind = kind
        policy.policyNumber = policyNumber
        policy.premium = premium
        policy.premiumRecurrence = premiumRecurrence
        policy.termEnd = termEnd
        policy.noticeMonths = noticeMonths
        policy.premiumEntry = premiumEntry
        policy.paper = paper
    }
}

extension Recurrence {
    /// " / month", after an amount.
    var everyText: String {
        switch self {
        case .monthly: String(localized: " / month")
        case .quarterly: String(localized: " / quarter")
        case .yearly: String(localized: " / year")
        default: ""
        }
    }
}
