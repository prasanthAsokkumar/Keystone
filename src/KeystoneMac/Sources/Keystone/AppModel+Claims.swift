import Foundation
import SwiftData
import KeystoneKit

/// A medical bill to claim back, with where it stands (S-080).
struct HealthClaim: Identifiable {
    let document: Document
    let stage: ClaimStage
    var id: PersistentIdentifier { document.persistentModelID }
}

/// A bill's claim fields, for Undo.
struct ClaimCopy {
    let sentOn, doneOn: Day?
    let paidBack: Decimal?
    let notNeeded, tracked: Bool

    init(_ document: Document) {
        sentOn = document.claimSentOn; doneOn = document.claimDoneOn; paidBack = document.claimPaidBack
        notNeeded = document.claimNotNeeded; tracked = document.claimTracked
    }

    func restore(to document: Document) {
        document.claimSentOn = sentOn; document.claimDoneOn = doneOn; document.claimPaidBack = paidBack
        document.claimNotNeeded = notNeeded; document.claimTracked = tracked
    }
}

extension AppModel {
    func claimStage(_ bill: Document) -> ClaimStage {
        HealthClaims.stage(sentOn: bill.claimSentOn, doneOn: bill.claimDoneOn, nothingToClaim: bill.claimNotNeeded)
    }

    private var healthInsurers: [String] { policies.filter(\.kind.isHealth).map(\.insurer) }

    /// Whether the bill is followed: it looks medical, or someone said so.
    func isClaimable(_ bill: Document) -> Bool { isClaimable(bill, insurers: healthInsurers) }

    private func isClaimable(_ bill: Document, insurers: [String]) -> Bool {
        guard bill.kind.isPayable, (bill.amount ?? 0) > 0 else { return false }
        return bill.claimTracked || HealthClaims.isMedicalBill(title: bill.title, sender: bill.sender,
                                                               category: bill.expense?.category ?? "", healthInsurers: insurers)
    }

    /// Open claims of the last 5 years, those to send first, the newest first.
    func claims(today: Day = .today) -> [HealthClaim] {
        let insurers = healthInsurers
        func rank(_ stage: ClaimStage) -> Int { stage == .toSend ? 0 : 1 }
        return fetch(Document.self)
            .filter { inView($0.member) && HealthClaims.lastDay(billDate: $0.date) >= today && isClaimable($0, insurers: insurers) }
            .map { HealthClaim(document: $0, stage: claimStage($0)) }
            .filter { $0.stage != .done && $0.stage != .nothingToClaim }
            .sorted { (rank($0.stage), $1.document.date) < (rank($1.stage), $0.document.date) }
    }

    /// For the whole household, as taxes need it, or only for the person shown now.
    func claimsPaidBack(in year: Int, shownOnly: Bool = false) -> Decimal {
        fetch(Document.self).filter { $0.claimDoneOn?.year == year && (!shownOnly || inView($0.member)) }.reduce(0) { $0 + ($1.claimPaidBack ?? 0) }
    }

    /// One line for bills not sent for a month, one for answers that take long.
    func claimsAttention(today: Day) -> [AttentionLine] {
        let late = claims(today: today).filter { HealthClaims.needsAttention($0.stage, billDate: $0.document.date, today: today) }
        func line(_ group: [HealthClaim], _ title: (Int, String) -> String) -> AttentionLine? {
            guard !group.isEmpty else { return nil }
            let total = Money.text(group.reduce(Decimal(0)) { $0 + ($1.document.amount ?? 0) })
            return AttentionLine(kind: .followUp, title: title(group.count, total),
                                 detail: group.prefix(3).map(\.document.title).joined(separator: ", "), isUrgent: false, target: .claims)
        }
        return [
            line(late.filter { $0.stage == .toSend }) { n, total in
                n == 1 ? String(localized: "1 medical bill not sent to the insurer · \(total)")
                    : String(localized: "\(n) medical bills not sent to the insurer · \(total)")
            },
            line(late.filter { $0.stage != .toSend }) { n, total in
                n == 1 ? String(localized: "No answer from the insurer on 1 medical bill · \(total)")
                    : String(localized: "No answer from the insurer on \(n) medical bills · \(total)")
            },
        ].compactMap { $0 }
    }

    // MARK: Changes, each with Undo

    private func change(_ bills: [Document], _ name: String, notice: String, _ change: (Document) -> Void) {
        guard !bills.isEmpty else { return }
        let old = bills.map { ($0.persistentModelID, ClaimCopy($0)) }
        bills.forEach(change)
        save()
        registerUndo(name, notice: notice) { model in
            for (id, copy) in old { model.document(id).map(copy.restore) }
            model.save()
            model.notice = nil
        }
    }

    func markClaimSent(_ bill: Document, on day: Day = .today) {
        change([bill], String(localized: "Mark as Sent"), notice: String(localized: "“\(bill.title)” is with the insurer")) { $0.claimSentOn = day }
    }

    /// The answer came. Nothing paid back is an answer too: the bill then counted towards the deductible.
    func finishClaim(_ bill: Document, paidBack: Decimal, on day: Day = .today) {
        let text = paidBack > 0 ? String(localized: "\(Money.exact(paidBack)) paid back for “\(bill.title)”")
            : String(localized: "“\(bill.title)” is done, with nothing paid back")
        change([bill], String(localized: "Enter Answer"), notice: text) {
            $0.claimDoneOn = day
            $0.claimPaidBack = paidBack
        }
    }

    func nothingToClaim(_ bills: [Document]) {
        let text = bills.count == 1 ? String(localized: "Nothing to claim for “\(bills[0].title)”")
            : String(localized: "Nothing to claim for \(bills.count) bills")
        change(bills, String(localized: "Nothing to Claim"), notice: text) { $0.claimNotNeeded = true }
    }

    func trackClaim(_ bill: Document) {
        change([bill], String(localized: "Claim from Health Insurer"), notice: String(localized: "“\(bill.title)” is on Insurance, under Medical Bills")) {
            $0.claimTracked = true
            $0.claimNotNeeded = false
        }
    }

    func reopenClaim(_ bill: Document) { reopenClaims([bill]) }

    func reopenClaims(_ bills: [Document]) {
        change(bills, String(localized: "Not Sent Yet"), notice: String(localized: "To send again")) {
            $0.claimSentOn = nil; $0.claimDoneOn = nil; $0.claimPaidBack = nil; $0.claimNotNeeded = false
        }
    }
}
