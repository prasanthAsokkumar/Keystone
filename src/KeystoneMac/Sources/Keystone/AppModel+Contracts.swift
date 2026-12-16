import Foundation
import SwiftData
import KeystoneKit

/// What the contract form holds while someone types (S-020).
struct ContractDraft: Equatable {
    var editing: PersistentIdentifier?
    var provider = ""
    var kind: ContractKind = .mobile
    var member: PersistentIdentifier?
    var costText = ""
    var costRecurrence: Recurrence = .monthly
    var hasTermEnd = true
    var termEnd = Day(Day.today.year, 12, 31).date()
    var noticeMonths = ContractKind.mobile.defaultNoticeMonths
    var renews = true
    var customerNumber = ""
    var notes = ""
    var moreOpen = false
    /// The cost becomes a repeating expense from this date.
    var addCost = false
    var costStart = Day(Day.today.year, Day.today.month, 1).adding(months: 1).date()
    var showErrors = false

    var cost: Decimal? { Money.parse(costText) }
    var providerError: String? {
        provider.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter who the contract is with.") : nil
    }
    var costError: String? {
        costText.trimmingCharacters(in: .whitespaces).isEmpty || (cost ?? -1) >= 0 ? nil : String(localized: "Enter the cost, or leave it empty.")
    }
    var isValid: Bool { providerError == nil && costError == nil }

    /// "Cancel by …, for the end of …", or when a contract without a term would end if cancelled today.
    var cancelByLine: String? {
        guard hasTermEnd else {
            let end = Deadlines.earliestEnd(noticeMonths: noticeMonths, today: .today)
            return String(localized: "Can be cancelled any time. Cancelled today, it ends on \(Formats.date(end)).")
        }
        guard let next = NoticeDeadline.next(termEnd: Day(termEnd), renews: renews, noticeMonths: noticeMonths, today: .today) else {
            return String(localized: "This term is over.")
        }
        return String(localized: "Cancel by \(Formats.date(next.cancelBy)), for the end of \(Formats.date(next.end))")
    }

    init(kind: ContractKind = .mobile) {
        self.kind = kind
        noticeMonths = kind.defaultNoticeMonths
    }

    init(contract: Contract) {
        editing = contract.persistentModelID
        provider = contract.provider
        kind = contract.kind
        member = contract.member?.persistentModelID
        costText = contract.cost == 0 ? "" : Money.number(contract.cost)
        costRecurrence = contract.costRecurrence
        hasTermEnd = contract.termEnd != nil
        termEnd = (contract.termEnd ?? Day(Day.today.year, 12, 31)).date()
        noticeMonths = contract.noticeMonths
        renews = contract.renews
        customerNumber = contract.customerNumber
        notes = contract.notes
        moreOpen = !customerNumber.isEmpty || !notes.isEmpty
        addCost = contract.costEntry != nil
        costStart = (contract.costEntry?.date ?? Day.today).date()
    }
}

extension AppModel {
    var contracts: [Contract] { fetch(Contract.self).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }

    func contract(_ id: PersistentIdentifier?) -> Contract? { live(id) }

    func newContract(kind: ContractKind = .mobile) {
        closeForms()
        contractForm = ContractDraft(kind: kind)
        show(.contracts)
    }

    func edit(_ contract: Contract) {
        closeForms()
        contractForm = ContractDraft(contract: contract)
    }

    @discardableResult
    func saveContractForm() -> Contract? {
        guard var draft = contractForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            contractForm = draft
            return nil
        }
        let contract = store(draft)
        show(.contracts)
        highlighted = contract.persistentModelID
        contractForm = nil
        return contract
    }

    /// Adds or updates the contract, with its cost in the expenses.
    func store(_ draft: ContractDraft) -> Contract {
        let contract = contract(draft.editing) ?? {
            let created = Contract(provider: "", kind: draft.kind)
            created.order = (contracts.map(\.order).max() ?? -1) + 1
            context.insert(created)
            return created
        }()
        contract.provider = draft.provider.trimmingCharacters(in: .whitespaces)
        contract.kind = draft.kind
        contract.member = member(draft.member)
        contract.cost = draft.cost ?? 0
        contract.costRecurrence = draft.costRecurrence
        contract.termEnd = draft.hasTermEnd ? Day(draft.termEnd) : nil
        contract.noticeMonths = draft.noticeMonths
        contract.renews = draft.renews
        contract.customerNumber = draft.customerNumber.trimmingCharacters(in: .whitespaces)
        contract.notes = draft.notes
        syncCost(of: contract, add: draft.addCost, from: Day(draft.costStart))
        save()
        return contract
    }

    /// The cost as a repeating expense in the kind's category; off removes it.
    func syncCost(of contract: Contract, add: Bool, from start: Day) {
        guard add, contract.cost > 0 else {
            if let entry = contract.costEntry {
                contract.costEntry = nil
                context.delete(entry)
            }
            return
        }
        let entry = contract.costEntry ?? {
            let created = Entry(summary: "", amount: contract.cost, kind: .expense, date: start)
            context.insert(created)
            contract.costEntry = created
            return created
        }()
        entry.summary = String(localized: "\(contract.provider) \(String(localized: contract.kind.title))")
        entry.amount = contract.cost
        entry.kind = .expense
        entry.recurrence = contract.costRecurrence == .oneTime ? .monthly : contract.costRecurrence
        entry.date = start
        entry.category = contract.kind.category
        entry.member = contract.member
    }

    /// Deletes contracts; their cost entries stay (money already planned). Undo brings them back.
    func delete(_ contracts: [Contract]) {
        guard !contracts.isEmpty else { return }
        let copies = contracts.map(ContractCopy.init)
        if let editing = contractForm?.editing, contracts.contains(where: { $0.persistentModelID == editing }) { contractForm = nil }
        contracts.forEach(context.delete)
        save()
        let text = contracts.count == 1 ? String(localized: "Deleted “\(contracts[0].provider)”") : String(localized: "Deleted \(contracts.count) contracts")
        registerUndo(String(localized: "Delete Contract"), notice: text) { model in
            copies.forEach { $0.restore(into: model.context) }
            model.save()
            model.notice = nil
        }
    }

    nonisolated static func detail(_ kind: LocalizedStringResource, _ member: Member?) -> String {
        member.map { "\(String(localized: kind)) · \($0.name)" } ?? String(localized: kind)
    }

    /// Every notice deadline of the next 12 months, contracts' and insurance policies' together.
    func deadlinesNextYear(today: Day = .today) -> [(item: DeadlineItem, open: () -> Void)] {
        var rows: [(DeadlineItem, () -> Void)] = []
        for contract in contracts where mayRead(contract.member) {
            guard let next = contract.nextDeadline(today: today) else { continue }
            rows.append((DeadlineItem(title: contract.provider, detail: Self.detail(contract.kind.title, contract.member),
                                      cancelBy: next.cancelBy, end: next.end), { [weak self] in self?.edit(contract) }))
        }
        for policy in policies where mayRead(policy.member) {
            guard let next = policy.nextDeadline(today: today) else { continue }
            rows.append((DeadlineItem(title: policy.insurer, detail: Self.detail(policy.kind.title, policy.member),
                                      cancelBy: next.cancelBy, end: next.end), { [weak self] in self?.edit(policy) }))
        }
        let kept = Deadlines.nextYear(rows.map(\.0), today: today)
        return kept.compactMap { item in rows.first { $0.0 == item }.map { (item, $0.1) } }
    }
}

private struct ContractCopy {
    let provider, customerNumber, notes: String
    let kind: ContractKind
    let member: Member?
    let cost: Decimal
    let costRecurrence: Recurrence
    let termEnd: Day?
    let renews: Bool
    let noticeMonths, order: Int
    let costEntry: Entry?
    let createdAt: Date

    init(_ c: Contract) {
        provider = c.provider; customerNumber = c.customerNumber; notes = c.notes; kind = c.kind; member = c.member
        cost = c.cost; costRecurrence = c.costRecurrence; termEnd = c.termEnd; renews = c.renews
        noticeMonths = c.noticeMonths; order = c.order; costEntry = c.costEntry; createdAt = c.createdAt
    }

    func restore(into context: ModelContext) {
        let c = Contract(provider: provider, kind: kind)
        c.customerNumber = customerNumber; c.notes = notes; c.member = member; c.cost = cost
        c.costRecurrence = costRecurrence; c.termEnd = termEnd; c.renews = renews; c.noticeMonths = noticeMonths
        c.order = order; c.costEntry = costEntry; c.createdAt = createdAt
        context.insert(c)
    }
}

extension ContractKind {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .mobile: "Mobile"
        case .internet: "Internet"
        case .tv: "TV"
        case .electricity: "Electricity"
        case .rent: "Rent"
        case .leasing: "Leasing"
        case .gym: "Gym"
        case .streaming: "Streaming"
        case .membership: "Membership"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .mobile: "iphone"
        case .internet: "wifi"
        case .tv: "tv"
        case .electricity: "bolt"
        case .rent: "house"
        case .leasing: "car"
        case .gym: "figure.run"
        case .streaming: "play.rectangle"
        case .membership: "person.crop.rectangle"
        case .other: "doc.plaintext"
        }
    }
}
