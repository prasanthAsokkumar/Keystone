import Foundation
import SwiftData
import KeystoneKit

/// Handle It (S-066): a case per matter. Starting one writes the letter from what Keystone knows; sending it files a
/// copy; the answer settles the matter in the household's data.
extension AppModel {
    var handledCases: [HandledCase] { fetch(HandledCase.self).sorted { $0.createdAt > $1.createdAt } }

    func handledCase(_ id: PersistentIdentifier?) -> HandledCase? { live(id) }
    /// For undo: a deleted case that was brought back has a new identifier but keeps its uuid.
    private func handledCase(uuid: UUID) -> HandledCase? { fetch(HandledCase.self).first { $0.uuid == uuid } }

    /// The stored model, or nil once it is deleted. `context.model(for:)` hands out a deleted one too, and touching
    /// that one ends the app; undo steps and open sheets can hold such identifiers.
    func live<T: PersistentModel>(_ id: PersistentIdentifier?) -> T? {
        id.flatMap { id in fetch(T.self).first { $0.persistentModelID == id } }
    }

    func openCase(for policy: InsurancePolicy) -> HandledCase? {
        handledCases.first { $0.isOpen && $0.kind.isCancellation && $0.policy === policy }
    }
    func openCase(for contract: Contract) -> HandledCase? {
        handledCases.first { $0.isOpen && $0.kind.isCancellation && $0.contract === contract }
    }
    /// Its letter is out, so the notice deadline is met and needs no more reminders.
    func isCancelling(_ policy: InsurancePolicy) -> Bool { openCase(for: policy)?.sentOn != nil }
    func isCancelling(_ contract: Contract) -> Bool { openCase(for: contract)?.sentOn != nil }

    /// Unsent letters and answers to chase: the sidebar's badge.
    var casesNeedingYou: Int {
        _ = dataVersion
        let today = Day.today
        return handledCases.filter { [.draft, .followUp].contains($0.stage(today: today)) }.count
    }

    /// A running policy or contract that goes on unless it is cancelled.
    func canCancel(_ policy: InsurancePolicy, today: Day = .today) -> Bool { policy.renews && !policy.insurer.isEmpty }
    func canCancel(_ contract: Contract, today: Day = .today) -> Bool { contract.termEnd == nil || contract.renews }

    // MARK: Starting

    func open(_ handled: HandledCase) {
        closeForms()
        caseSheet = CaseDraft(handled)
    }

    /// Opens the policy's case, or writes its cancellation.
    func cancel(_ policy: InsurancePolicy, finding: String = "", today: Day = .today) {
        if let handled = openCase(for: policy) { return open(handled) }
        var draft = CaseDraft(kind: .cancelPolicy)
        draft.recipient = policy.insurer
        draft.reference = policy.policyNumber
        draft.subject = Letters.name(of: policy.kind, in: draft.language)
        draft.policy = policy.persistentModelID
        if let next = policy.nextDeadline(today: today) {
            draft.hasDate = true
            draft.date = next.end.date()
            draft.arriveBy = next.cancelBy
        }
        draft.finding = finding
        start(draft, member: policy.member, today: today)
    }

    func cancel(_ contract: Contract, finding: String = "", today: Day = .today) {
        if let handled = openCase(for: contract) { return open(handled) }
        var draft = CaseDraft(kind: .cancelContract)
        draft.recipient = contract.provider
        draft.reference = contract.customerNumber
        draft.subject = Letters.name(of: contract.kind, in: draft.language)
        draft.contract = contract.persistentModelID
        if let next = contract.nextDeadline(today: today) {
            draft.hasDate = true
            draft.date = next.end.date()
            draft.arriveBy = next.cancelBy
        }
        draft.finding = finding
        start(draft, member: contract.member, today: today)
    }

    /// Queries a bill or asks to pay it in instalments.
    func handle(_ bill: Document, as kind: CaseKind, today: Day = .today) {
        if let handled = handledCases.first(where: { $0.isOpen && $0.kind == kind && $0.bill === bill }) { return open(handled) }
        var draft = CaseDraft(kind: kind)
        draft.recipient = bill.sender
        draft.reference = bill.paymentReference
        draft.subject = bill.title
        draft.hasDate = true
        draft.date = bill.date.date()
        draft.amountText = (kind == .instalments ? bill.amountLeft : bill.amount ?? 0).nonZeroText
        draft.arriveBy = bill.nextDueDate.flatMap { $0 >= today ? $0 : nil }
        draft.bill = bill.persistentModelID
        if kind == .instalments {
            draft.hasPaidOn = true
            draft.paidOn = max(bill.nextDueDate ?? today, today.adding(months: 1)).date()
        }
        start(draft, member: bill.member, today: today)
    }

    /// Reports a defect; with `paid`, asks for a repair's money back instead.
    func claim(on warranty: Warranty, paid: Decimal? = nil, paidOn: Day? = nil, finding: String = "", today: Day = .today) {
        if let handled = handledCases.first(where: { $0.isOpen && $0.warranty === warranty }) { return open(handled) }
        var draft = CaseDraft(kind: .warrantyClaim)
        draft.recipient = warranty.store
        draft.subject = warranty.item
        draft.hasDate = true
        draft.date = warranty.purchased.date()
        draft.arriveBy = warranty.until >= today ? warranty.until : nil
        draft.warranty = warranty.persistentModelID
        draft.paidText = paid?.nonZeroText ?? ""
        if let paidOn { draft.hasPaidOn = true; draft.paidOn = paidOn.date() }
        draft.finding = finding
        start(draft, member: warranty.member, today: today)
    }

    func askForMoneyBack(_ amount: Decimal? = nil, from recipient: String = "", about subject: String = "", paidOn: Day? = nil,
                         member: Member? = nil, finding: String = "", today: Day = .today) {
        var draft = CaseDraft(kind: .refund)
        draft.recipient = recipient
        draft.subject = subject
        draft.paidText = amount?.nonZeroText ?? ""
        if let paidOn { draft.hasPaidOn = true; draft.paidOn = paidOn.date() }
        draft.finding = finding
        start(draft, member: member, today: today)
    }

    /// A cancellation of something Keystone has no contract for, like a subscription found in the bookings.
    func cancelUnknown(recipient: String, member: Member?, finding: String = "", today: Day = .today) {
        var draft = CaseDraft(kind: .cancelContract)
        draft.recipient = recipient
        draft.subject = Letters.name(of: ContractKind.other, in: draft.language)
        draft.finding = finding
        start(draft, member: member, today: today)
    }

    /// Asks the tax office for more time: for last year's return, until 30 September (or three months from now).
    func askForMoreTaxTime(today: Day = .today) {
        if let handled = handledCases.first(where: { $0.isOpen && $0.kind == .taxExtension }) { return open(handled) }
        var draft = CaseDraft(kind: .taxExtension)
        draft.recipient = fetch(Document.self).filter(\.isTaxPaper).filter { !$0.sender.isEmpty }
            .max { $0.date < $1.date }?.sender ?? ""
        draft.subject = String(today.year - 1)
        draft.hasDate = true
        let autumn = Day(today.year, 9, 30)
        draft.date = (today.adding(months: 1) < autumn ? autumn : today.adding(months: 3)).date()
        let march = Day(today.year, 3, 31)
        draft.arriveBy = march >= today ? march : nil
        start(draft, member: nil, today: today)
    }

    /// Fills in who signs and the addresses known from earlier letters, then opens the sheet.
    private func start(_ draft: CaseDraft, member: Member?, today: Day) {
        var draft = draft
        draft.member = member?.persistentModelID
        let isChild = member?.birthDate.map { Household.age(born: $0, on: today) < 18 } ?? false
        let adult = members.first { $0.birthDate.map { Household.age(born: $0, on: today) >= 18 } ?? true }
        let signer = isChild ? adult : member ?? adult
        let last = settings.letterName
        // "Anna Meier" signed the last letter: keep it when this one is Anna's too.
        let sameSigner = !last.isEmpty && (member == nil || isChild || last.localizedCaseInsensitiveContains(signer?.name ?? last))
        draft.senderName = sameSigner ? last : signer?.name ?? ""
        draft.senderAddress = settings.letterAddress
        if isChild, let member { draft.concerns = member.name }
        if draft.recipientAddress.isEmpty, !draft.recipient.isEmpty,
           let earlier = handledCases.first(where: { !$0.recipientAddress.isEmpty && $0.recipient.caseInsensitiveCompare(draft.recipient) == .orderedSame }) {
            draft.recipientAddress = earlier.recipientAddress
            draft.language = earlier.language
        }
        translateSubject(of: &draft)
        closeForms()
        show(.cases)
        caseSheet = draft
    }

    /// Names the policy or contract in the letter's language, unless the user wrote their own subject.
    func translateSubject(of draft: inout CaseDraft) {
        let names = LetterLanguage.allCases.compactMap { caseName(draft, in: $0) }
        guard names.contains(draft.subject), let name = caseName(draft, in: draft.language) else { return }
        draft.subject = name
    }

    private func caseName(_ draft: CaseDraft, in language: LetterLanguage) -> String? {
        guard draft.kind.isCancellation else { return nil }
        if let policy = draft.policy.flatMap({ context.model(for: $0) as? InsurancePolicy }) { return Letters.name(of: policy.kind, in: language) }
        return Letters.name(of: contract(draft.contract)?.kind ?? .other, in: language)
    }

    // MARK: Saving and sending

    /// Keeps the letter as a draft case; the address and name are kept for the next letters.
    @discardableResult
    func saveCaseSheet() -> HandledCase? {
        guard let draft = caseSheet, draft.chasing == nil else { return nil }
        let handled = store(draft)
        save()
        highlighted = handled.persistentModelID
        caseSheet = nil
        return handled
    }

    private func store(_ draft: CaseDraft) -> HandledCase {
        let handled = handledCase(draft.editing) ?? {
            let created = HandledCase(kind: draft.kind)
            context.insert(created)
            return created
        }()
        draft.save(to: handled)
        handled.member = member(draft.member)
        handled.policy = draft.policy.flatMap { context.model(for: $0) as? InsurancePolicy }
        handled.contract = contract(draft.contract)
        handled.bill = document(draft.bill)
        handled.warranty = draft.warranty.flatMap { context.model(for: $0) as? Warranty }
        if !handled.senderAddress.isEmpty { settings.letterAddress = handled.senderAddress }
        if !handled.senderName.isEmpty { settings.letterName = handled.senderName }
        return handled
    }

    /// Mark as Sent: the user posted the letter. Files its PDF and waits for the answer.
    @discardableResult
    func markCaseSent(on today: Day = .today) -> HandledCase? {
        guard var draft = caseSheet else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            caseSheet = draft
            return nil
        }
        let letter: Document
        do {
            letter = try fileLetter(draft, on: today)
        } catch {
            notice = Notice(text: String(localized: "Keystone could not file the letter: \(error.localizedDescription)"))
            return nil
        }
        let handled: HandledCase
        let before: (sent: Day?, first: Day?, followUp: Day?, reminder: PersistentIdentifier?)
        if let first = draft.chasing, let existing = handledCase(draft.editing) {
            handled = existing
            before = (existing.sentOn, existing.firstSentOn, existing.followUpOn, existing.reminder?.persistentModelID)
            handled.firstSentOn = first
            handled.reminder = letter
        } else {
            handled = store(draft)
            before = (nil, nil, nil, nil)
            handled.letter = letter
        }
        handled.sentOn = today
        handled.followUpOn = CaseDates.followUp(sent: today, arriveBy: handled.arriveBy)
        save()
        show(.cases)
        highlighted = handled.persistentModelID
        caseSheet = nil
        let uuid = handled.uuid, letterID = letter.persistentModelID
        registerUndo(String(localized: "Mark as Sent"),
                     notice: String(localized: "Filed a copy. Keystone reminds you on \(Formats.date(handled.followUpOn ?? today)) if no answer comes.")) { model in
            if let letter: Document = model.live(letterID) {
                _ = try? model.filer.delete(letter.path)
                model.context.delete(letter)
            }
            if let handled = model.handledCase(uuid: uuid) {
                handled.sentOn = before.sent; handled.firstSentOn = before.first
                handled.followUpOn = before.followUp; handled.reminder = model.live(before.reminder)
                if before.sent == nil { handled.letter = nil }
            }
            model.caseSheet = nil
            model.save()
            model.notice = nil
        }
        return handled
    }

    /// The reminder letter, in the first one's language, opened for a look before it is posted.
    func chase(_ handled: HandledCase) {
        var draft = CaseDraft(handled)
        draft.ownText = nil
        draft.chasing = handled.firstSentOn ?? handled.sentOn
        caseSheet = draft
    }

    // MARK: The answer

    /// A paper from the recipient filed since the letter went out, not linked yet.
    func possibleAnswer(to handled: HandledCase) -> Document? {
        guard handled.isOpen, handled.answer == nil, let sent = handled.firstSentOn ?? handled.sentOn else { return nil }
        return answerCandidates(for: handled).first {
            $0.date >= sent && DuplicateFinder.sameSender($0.sender, handled.recipient)
        }
    }

    /// Papers that can be the answer: not a bill being handled or a letter of a case, newest first.
    func answerCandidates(for handled: HandledCase) -> [Document] {
        let letters = Set(handledCases.flatMap { [$0.letter, $0.reminder, $0.bill] }.compactMap { $0?.persistentModelID })
        return fetch(Document.self)
            .filter { !letters.contains($0.persistentModelID) && $0.createdAt >= handled.createdAt }
            .sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    /// They confirmed or agreed: the policy or contract ends with its payments, or the bill is split into parts.
    func settle(_ handled: HandledCase, end: Day? = nil, on today: Day = .today) {
        var undo: [(AppModel) -> Void] = []
        if handled.kind.isCancellation, let end {
            if let policy = handled.policy {
                let id = policy.persistentModelID, old = (policy.termEnd, policy.renews)
                undo.append { model in
                    guard let policy: InsurancePolicy = model.live(id) else { return }
                    (policy.termEnd, policy.renews) = old
                }
                policy.termEnd = end
                policy.renews = false
                if let entry = policy.premiumEntry { undo.append(stop(entry, on: end)) }
            }
            if let contract = handled.contract {
                let id = contract.persistentModelID, old = (contract.termEnd, contract.renews)
                undo.append { model in
                    guard let contract: Contract = model.live(id) else { return }
                    (contract.termEnd, contract.renews) = old
                }
                contract.termEnd = end
                contract.renews = false
                if let entry = contract.costEntry { undo.append(stop(entry, on: end)) }
            }
        }
        if handled.kind == .instalments, let bill = handled.bill, bill.isOpenBill, !bill.hasInstalments, let total = bill.amount {
            let id = bill.persistentModelID, category = bill.expense?.category
            let first = handled.paidOn ?? today.adding(months: 1)
            syncParts(of: bill, InstalmentPlan.split(total: total, count: handled.parts, first: first).map {
                DocumentDraft.PartDraft(date: $0.dueDate.date(), amountText: Money.number($0.amount))
            })
            if let category { syncExpense(of: bill, add: true, category: category) }
            undo.append { model in
                guard let bill: Document = model.live(id) else { return }
                model.syncParts(of: bill, [])
                model.syncExpense(of: bill, add: category != nil, category: category ?? "")
            }
        }
        finish(handled, .accepted, on: today, undo: undo)
    }

    /// Closes the case without the result asked for. Deadlines remind again.
    func closeCase(_ handled: HandledCase, on today: Day = .today) {
        finish(handled, .closed, on: today, undo: [])
    }

    /// Back to waiting. What the answer changed stays; Undo right after settling takes that back too.
    func reopen(_ handled: HandledCase) {
        handled.outcome = nil
        handled.closedOn = nil
        save()
    }

    private func finish(_ handled: HandledCase, _ outcome: CaseOutcome, on today: Day, undo: [(AppModel) -> Void]) {
        handled.outcome = outcome
        handled.closedOn = today
        save()
        caseSheet = nil
        let uuid = handled.uuid
        let text = outcome == .accepted ? String(localized: "Settled with \(handled.recipient)")
            : String(localized: "Closed the case with \(handled.recipient)")
        registerUndo(outcome == .accepted ? String(localized: "Settle Case") : String(localized: "Close Case"), notice: text) { model in
            undo.forEach { $0(model) }
            if let handled = model.handledCase(uuid: uuid) { handled.outcome = nil; handled.closedOn = nil }
            model.save()
            model.notice = nil
        }
    }

    /// Ends a payment with its contract; returns how to undo it.
    func stop(_ entry: Entry, on end: Day) -> (AppModel) -> Void {
        let id = entry.persistentModelID, old = entry.endDate
        if entry.endDate.map({ $0 > end }) ?? true { entry.endDate = end }
        return { model in (model.live(id) as Entry?)?.endDate = old }
    }

    /// Deletes the case; its filed letters stay under Documents.
    func delete(_ handled: HandledCase) {
        let copy = CaseCopy(handled)
        if caseSheet?.editing == handled.persistentModelID { caseSheet = nil }
        context.delete(handled)
        save()
        registerUndo(String(localized: "Delete Case"), notice: String(localized: "Deleted the case with \(copy.draft.recipient)")) { model in
            copy.restore(into: model.context)
            model.save()
            model.notice = nil
        }
    }
}

private struct CaseCopy {
    let draft: CaseDraft
    let sentOn, firstSentOn, followUpOn, closedOn: Day?
    let outcome: CaseOutcome?
    let member: Member?, policy: InsurancePolicy?, contract: Contract?, warranty: Warranty?
    let bill, letter, reminder, answer: Document?
    let createdAt: Date
    let uuid: UUID

    init(_ c: HandledCase) {
        draft = CaseDraft(c)
        sentOn = c.sentOn; firstSentOn = c.firstSentOn; followUpOn = c.followUpOn; closedOn = c.closedOn; outcome = c.outcome
        member = c.member; policy = c.policy; contract = c.contract; warranty = c.warranty
        bill = c.bill; letter = c.letter; reminder = c.reminder; answer = c.answer
        createdAt = c.createdAt; uuid = c.uuid
    }

    func restore(into context: ModelContext) {
        let c = HandledCase(kind: draft.kind)
        context.insert(c)
        draft.save(to: c)
        c.sentOn = sentOn; c.firstSentOn = firstSentOn; c.followUpOn = followUpOn; c.closedOn = closedOn; c.outcome = outcome
        c.member = member; c.policy = policy; c.contract = contract; c.warranty = warranty
        c.bill = bill; c.letter = letter; c.reminder = reminder; c.answer = answer
        c.createdAt = createdAt; c.uuid = uuid
    }
}

extension Decimal {
    /// For an amount field: empty for 0.
    var nonZeroText: String { self == 0 ? "" : Money.number(self) }
}
