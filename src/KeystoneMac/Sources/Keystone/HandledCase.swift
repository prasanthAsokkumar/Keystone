import Foundation
import SwiftData
import KeystoneKit

/// One matter with a company or office, from its letter to the answer (S-066). Keystone never sends the letter itself.
@Model
final class HandledCase {
    var kind: CaseKind = CaseKind.cancelContract
    var recipient: String = ""
    var recipientAddress: String = ""
    /// Policy, customer or invoice number.
    var reference: String = ""
    /// What it is about, as the letter names it.
    var subject: String = ""
    var language: LetterLanguage = LetterLanguage.german
    /// The person it concerns when they don't sign themselves.
    var concerns: String = ""
    /// The end asked for, the bill's date, the purchase date or the new tax deadline.
    var date: Day?
    var amount: Decimal?
    var details: String = ""
    var parts: Int = 3
    /// Money paid that should come back; for instalments `paidOn` is the first one's date.
    var paid: Decimal?
    var paidOn: Day?
    var senderName: String = ""
    var senderAddress: String = ""
    /// The letter's text when the user changed it; empty uses the written one.
    var ownText: String = ""
    /// The last day the letter must arrive.
    var arriveBy: Day?
    var sentOn: Day?
    /// Set once a reminder letter went out: the first letter's day. `sentOn` is then the reminder's.
    var firstSentOn: Day?
    var followUpOn: Day?
    var outcome: CaseOutcome?
    var closedOn: Day?
    /// The Money Found result it acts on (S-067), so that one isn't shown again.
    var finding: String = ""
    // The inverses are on the other models, so deleting one of them clears the link here.
    var member: Member?
    var policy: InsurancePolicy?
    var contract: Contract?
    var bill: Document?
    var warranty: Warranty?
    /// The filed copies: the letter, the last reminder, and their answer.
    var letter: Document?
    var reminder: Document?
    var answer: Document?
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()

    init(kind: CaseKind) { self.kind = kind }

    func stage(today: Day) -> CaseStage {
        CaseStage.of(sentOn: sentOn, followUpOn: followUpOn, outcome: outcome, today: today)
    }
    var isOpen: Bool { outcome == nil }

    /// "Sent 3 Dec 2026 · follow up on 24 Dec 2026".
    @MainActor func stageText(today: Day) -> String {
        switch stage(today: today) {
        case .draft: return String(localized: "Not sent yet")
        case .waiting, .followUp:
            if let answer { return String(localized: "Answered on \(Formats.date(answer.date))") }
            let sent = sentOn.map { String(localized: "Sent \(Formats.date($0))") } ?? ""
            guard let followUpOn else { return sent }
            return sent + " · " + (followUpOn <= today ? String(localized: "time to follow up")
                                   : String(localized: "follow up on \(Formats.date(followUpOn))"))
        case .done(.accepted):
            return closedOn.map { String(localized: "Settled on \(Formats.date($0))") } ?? String(localized: "Settled")
        case .done(.closed):
            return closedOn.map { String(localized: "Closed on \(Formats.date($0))") } ?? String(localized: "Closed")
        }
    }
}

extension CaseKind {
    var title: String {
        switch self {
        case .cancelPolicy, .cancelContract: String(localized: "Cancellation")
        case .disputeBill: String(localized: "Bill Query")
        case .instalments: String(localized: "Paying in Instalments")
        case .warrantyClaim: String(localized: "Warranty Claim")
        case .refund: String(localized: "Money Back")
        case .taxExtension: String(localized: "More Time for the Tax Return")
        }
    }

    var symbol: String {
        switch self {
        case .cancelPolicy: "umbrella"
        case .cancelContract: "signature"
        case .disputeBill: "questionmark.circle"
        case .instalments: "calendar"
        case .warrantyClaim: "checkmark.seal"
        case .refund: "arrow.uturn.backward.circle"
        case .taxExtension: "building.columns"
        }
    }
}

extension LetterLanguage {
    var title: String {
        switch self {
        case .german: String(localized: "German")
        case .french: String(localized: "French")
        case .english: String(localized: "English")
        }
    }
}
