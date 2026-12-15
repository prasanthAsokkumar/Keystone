import Foundation
import SwiftData
import KeystoneKit

/// The case sheet's fields while a letter is written (S-066).
struct CaseDraft: Equatable, Identifiable {
    let id = UUID()
    var editing: PersistentIdentifier?
    var kind: CaseKind
    var recipient = "", recipientAddress = ""
    var reference = "", subject = "", concerns = "", details = ""
    var language = LetterLanguage.german
    var hasDate = false
    var date = Day.today.date()
    var amountText = ""
    var parts = 3
    var paidText = ""
    var hasPaidOn = false
    var paidOn = Day.today.date()
    var senderName = "", senderAddress = ""
    /// The user's own version of the text; nil while Keystone writes it.
    var ownText: String?
    var arriveBy: Day?
    var finding = ""
    var member: PersistentIdentifier?
    var policy: PersistentIdentifier?
    var contract: PersistentIdentifier?
    var bill: PersistentIdentifier?
    var warranty: PersistentIdentifier?
    /// Writing a reminder letter for a case already sent: the first letter's day.
    var chasing: Day?
    var showErrors = false

    init(kind: CaseKind) { self.kind = kind }

    init(_ handled: HandledCase) {
        kind = handled.kind
        editing = handled.persistentModelID
        recipient = handled.recipient; recipientAddress = handled.recipientAddress
        reference = handled.reference; subject = handled.subject; concerns = handled.concerns; details = handled.details
        language = handled.language
        hasDate = handled.date != nil
        if let day = handled.date { date = day.date() }
        amountText = handled.amount.map { Money.number($0) } ?? ""
        parts = handled.parts
        paidText = handled.paid.map { Money.number($0) } ?? ""
        hasPaidOn = handled.paidOn != nil
        if let day = handled.paidOn { paidOn = day.date() }
        senderName = handled.senderName; senderAddress = handled.senderAddress
        ownText = handled.ownText.isEmpty ? nil : handled.ownText
        arriveBy = handled.arriveBy
        finding = handled.finding
        member = handled.member?.persistentModelID
        policy = handled.policy?.persistentModelID
        contract = handled.contract?.persistentModelID
        bill = handled.bill?.persistentModelID
        warranty = handled.warranty?.persistentModelID
    }

    func save(to handled: HandledCase) {
        func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        handled.kind = kind
        handled.recipient = trimmed(recipient); handled.recipientAddress = trimmed(recipientAddress)
        handled.reference = trimmed(reference); handled.subject = trimmed(subject)
        handled.concerns = trimmed(concerns); handled.details = trimmed(details)
        handled.language = language
        handled.date = hasDate ? Day(date) : nil
        handled.amount = amount
        handled.parts = parts
        handled.paid = paid
        handled.paidOn = hasPaidOn ? Day(paidOn) : nil
        handled.senderName = trimmed(senderName); handled.senderAddress = trimmed(senderAddress)
        handled.ownText = ownText ?? ""
        handled.arriveBy = arriveBy
        handled.finding = finding
    }

    var amount: Decimal? { Money.parse(amountText).flatMap { $0 > 0 ? $0 : nil } }
    var paid: Decimal? { Money.parse(paidText).flatMap { $0 > 0 ? $0 : nil } }

    var facts: LetterFacts {
        var facts = LetterFacts(kind: kind)
        facts.reference = reference.trimmingCharacters(in: .whitespaces)
        facts.subject = subject.trimmingCharacters(in: .whitespaces)
        facts.concerns = concerns.trimmingCharacters(in: .whitespaces)
        facts.date = hasDate ? Day(date) : nil
        facts.amount = amount
        facts.details = details
        facts.parts = parts
        facts.paid = paid
        facts.paidOn = hasPaidOn ? Day(paidOn) : nil
        facts.signer = senderName.trimmingCharacters(in: .whitespaces)
        facts.firstSent = chasing
        return facts
    }

    var letter: LetterText {
        var letter = Letters.write(facts, in: language)
        if let ownText { letter.body = ownText }
        return letter
    }

    private func missing(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var recipientError: String? { missing(recipient) ? String(localized: "Enter who the letter goes to.") : nil }
    var senderError: String? { missing(senderName) ? String(localized: "Enter the name that signs.") : nil }
    var addressError: String? { missing(senderAddress) ? String(localized: "Enter your street and town.") : nil }
    var subjectError: String? {
        kind != .taxExtension && missing(subject) ? String(localized: "Enter what the letter is about.") : nil
    }
    var paidError: String? { kind == .refund && paid == nil ? String(localized: "Enter the amount to get back.") : nil }
    var isValid: Bool { [recipientError, senderError, addressError, subjectError, paidError].allSatisfy { $0 == nil } }
}
