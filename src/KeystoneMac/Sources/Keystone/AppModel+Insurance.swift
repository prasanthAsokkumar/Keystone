import Foundation
import SwiftData
import KeystoneKit

/// What the insurance form holds while someone types (S-017).
struct InsuranceDraft: Equatable {
    var editing: PersistentIdentifier?
    var insurer = ""
    var kind: InsuranceKind = .healthBasic
    var member: PersistentIdentifier?
    var premiumText = ""
    var premiumRecurrence: Recurrence = .monthly
    var deductibleText = ""
    var hasTermEnd = true
    var termEnd = Day(Day.today.year, 12, 31).date()
    var noticeMonths = 1
    var renews = true
    var policyNumber = ""
    var notes = ""
    var moreOpen = false
    /// The premium becomes a repeating expense from this date (S-017).
    var addPremium = false
    var premiumStart = Day(Day.today.year, Day.today.month, 1).adding(months: 1).date()
    var showErrors = false

    var premium: Decimal? { Money.parse(premiumText) }
    var deductible: Decimal? { Money.parse(deductibleText) }
    var insurerError: String? {
        insurer.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter the insurer.") : nil
    }
    var premiumError: String? {
        premiumText.trimmingCharacters(in: .whitespaces).isEmpty || (premium ?? -1) >= 0 ? nil : String(localized: "Enter the premium, or leave it empty.")
    }
    var isValid: Bool { insurerError == nil && premiumError == nil }

    /// "Cancel by 30 Sep 2027 for the end of 31 Dec 2027", worked out as the form changes.
    var cancelByLine: String? {
        guard hasTermEnd, let next = NoticeDeadline.next(termEnd: Day(termEnd), renews: renews, noticeMonths: noticeMonths, today: .today) else {
            return hasTermEnd ? String(localized: "This term is over.") : nil
        }
        return String(localized: "Cancel by \(Formats.date(next.cancelBy)), for the end of \(Formats.date(next.end))")
    }

    init(kind: InsuranceKind = .healthBasic) {
        self.kind = kind
        noticeMonths = kind.defaultNoticeMonths
        premiumRecurrence = kind.isHealth ? .monthly : .yearly
    }

    init(policy: InsurancePolicy) {
        editing = policy.persistentModelID
        insurer = policy.insurer
        kind = policy.kind
        member = policy.member?.persistentModelID
        premiumText = policy.premium == 0 ? "" : Money.number(policy.premium)
        premiumRecurrence = policy.premiumRecurrence
        deductibleText = policy.deductible.map { Money.number($0, cents: false) } ?? ""
        hasTermEnd = policy.termEnd != nil
        termEnd = (policy.termEnd ?? Day(Day.today.year, 12, 31)).date()
        noticeMonths = policy.noticeMonths
        renews = policy.renews
        policyNumber = policy.policyNumber
        notes = policy.notes
        moreOpen = !policyNumber.isEmpty || !notes.isEmpty
        addPremium = policy.premiumEntry != nil
        premiumStart = (policy.premiumEntry?.date ?? Day.today).date()
    }
}

extension AppModel {
    var policies: [InsurancePolicy] { fetch(InsurancePolicy.self).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }

    func policy(_ id: PersistentIdentifier?) -> InsurancePolicy? { id.flatMap { context.model(for: $0) as? InsurancePolicy } }

    func newPolicy(kind: InsuranceKind = .healthBasic, member: PersistentIdentifier? = nil) {
        closeForms()
        var draft = InsuranceDraft(kind: kind)
        draft.member = member
        insuranceForm = draft
        sidebar = .insurance
    }

    func edit(_ policy: InsurancePolicy) {
        closeForms()
        insuranceForm = InsuranceDraft(policy: policy)
    }

    @discardableResult
    func saveInsuranceForm() -> InsurancePolicy? {
        guard var draft = insuranceForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            insuranceForm = draft
            return nil
        }
        let policy = policy(draft.editing) ?? {
            let created = InsurancePolicy(insurer: "", kind: draft.kind)
            created.order = (policies.map(\.order).max() ?? -1) + 1
            context.insert(created)
            return created
        }()
        policy.insurer = draft.insurer.trimmingCharacters(in: .whitespaces)
        policy.kind = draft.kind
        policy.member = member(draft.member)
        policy.premium = draft.premium ?? 0
        policy.premiumRecurrence = draft.premiumRecurrence
        policy.deductible = draft.kind == .healthBasic ? draft.deductible : nil
        policy.termEnd = draft.hasTermEnd ? Day(draft.termEnd) : nil
        policy.noticeMonths = draft.noticeMonths
        policy.renews = draft.renews
        policy.policyNumber = draft.policyNumber.trimmingCharacters(in: .whitespaces)
        policy.notes = draft.notes
        syncPremium(of: policy, add: draft.addPremium, from: Day(draft.premiumStart))
        save()
        sidebar = .insurance
        highlighted = policy.persistentModelID
        insuranceForm = nil
        return policy
    }

    /// The premium as a repeating expense in Health insurance or Other insurance; off removes it.
    func syncPremium(of policy: InsurancePolicy, add: Bool, from start: Day) {
        guard add, policy.premium > 0 else {
            if let entry = policy.premiumEntry {
                policy.premiumEntry = nil
                context.delete(entry)
            }
            return
        }
        let entry = policy.premiumEntry ?? {
            let created = Entry(summary: "", amount: policy.premium, kind: .expense, date: start)
            context.insert(created)
            policy.premiumEntry = created
            return created
        }()
        entry.summary = String(localized: "\(policy.insurer) \(String(localized: policy.kind.title))")
        entry.amount = policy.premium
        entry.kind = .expense
        entry.recurrence = policy.premiumRecurrence == .oneTime ? .yearly : policy.premiumRecurrence
        entry.date = start
        entry.category = policy.kind.category
        entry.member = policy.member
    }

    /// Marks a common insurance "doesn't apply" (or back); remembered with the household's settings, with Undo.
    func setCover(_ kind: InsuranceKind, hidden: Bool) {
        var list = settings.hiddenCover.filter { $0 != kind.rawValue }
        if hidden { list.append(kind.rawValue) }
        settings.hiddenCover = list
        save()
        guard hidden else { return }
        registerUndo(String(localized: "Doesn’t Apply"),
                     notice: String(localized: "“\(String(localized: kind.title))” hidden from Your Cover")) { model in
            model.setCover(kind, hidden: false)
            model.notice = nil
        }
    }

    /// Deletes policies; their premium entries stay (money already planned). Undo brings them back.
    func delete(_ policies: [InsurancePolicy]) {
        guard !policies.isEmpty else { return }
        let copies = policies.map(PolicyCopy.init)
        if let editing = insuranceForm?.editing, policies.contains(where: { $0.persistentModelID == editing }) { insuranceForm = nil }
        policies.forEach(context.delete)
        save()
        let text = policies.count == 1 ? String(localized: "Deleted “\(policies[0].insurer)”") : String(localized: "Deleted \(policies.count) policies")
        registerUndo(String(localized: "Delete Insurance"), notice: text) { model in
            copies.forEach { $0.restore(into: model.context) }
            model.save()
            model.notice = nil
        }
    }
}

private struct PolicyCopy {
    let insurer, policyNumber, notes: String
    let kind: InsuranceKind
    let member: Member?
    let premium: Decimal
    let premiumRecurrence: Recurrence
    let termEnd: Day?
    let renews: Bool
    let noticeMonths, order: Int
    let deductible: Decimal?
    let premiumEntry: Entry?
    let createdAt: Date

    init(_ p: InsurancePolicy) {
        insurer = p.insurer; policyNumber = p.policyNumber; notes = p.notes; kind = p.kind; member = p.member
        premium = p.premium; premiumRecurrence = p.premiumRecurrence; termEnd = p.termEnd; renews = p.renews
        noticeMonths = p.noticeMonths; order = p.order; deductible = p.deductible; premiumEntry = p.premiumEntry; createdAt = p.createdAt
    }

    func restore(into context: ModelContext) {
        let p = InsurancePolicy(insurer: insurer, kind: kind)
        p.policyNumber = policyNumber; p.notes = notes; p.member = member; p.premium = premium
        p.premiumRecurrence = premiumRecurrence; p.termEnd = termEnd; p.renews = renews; p.noticeMonths = noticeMonths
        p.order = order; p.deductible = deductible; p.premiumEntry = premiumEntry; p.createdAt = createdAt
        context.insert(p)
    }
}

extension InsuranceKind {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .healthBasic: "Health Insurance (Basic)"
        case .healthSupplementary: "Health Insurance (Supplementary)"
        case .accident: "Accident"
        case .householdLiability: "Household Contents and Liability"
        case .householdContents: "Household Contents"
        case .privateLiability: "Private Liability"
        case .building: "Building"
        case .car: "Car and Motorbike"
        case .legalProtection: "Legal Protection"
        case .life: "Life"
        case .incomeProtection: "Income Protection"
        case .travel: "Travel"
        case .pet: "Pet"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .healthBasic, .healthSupplementary: "cross.case"
        case .accident: "bandage"
        case .householdLiability, .householdContents: "sofa"
        case .privateLiability: "person.badge.shield.checkmark"
        case .building: "house"
        case .car: "car"
        case .legalProtection: "scale.3d"
        case .life: "heart"
        case .incomeProtection: "banknote"
        case .travel: "airplane"
        case .pet: "pawprint"
        case .other: "umbrella"
        }
    }
}
