import Foundation
import SwiftData
import KeystoneKit

/// M8's checks: the big bills reserve (S-079), medical bills to claim back (S-080) and what the household may be entitled to (S-081).
extension SelfTest {
    static func runM8(_ model: AppModel) async {
        reserve(model, today: .today)
        claims(model, today: .today)
        entitlements(model, today: .today)
        model.notice = nil
        model.undoManager?.removeAllActions()
        model.save()
    }

    private static func reserve(_ model: AppModel, today: Day) {
        let savedAccount = model.settings.reserveAccount, savedTransfer = model.settings.reserveTransfer
        model.settings.reserveAccount = ""
        model.settings.reserveTransfer = ""
        let before = model.billReserve().plan
        let yearly = Entry(summary: "Selftest yearly", amount: 1_200, kind: .expense, recurrence: .yearly, date: today.adding(months: -2))
        let monthly = Entry(summary: "Selftest monthly", amount: 500, kind: .expense, recurrence: .monthly, date: today.adding(months: -2))
        let pot = Account(name: "Selftest pot", kind: .savings, order: 98)
        let bill = Document(title: "Selftest open bill", kind: .bill, date: today)
        bill.amount = 600
        bill.dueDate = today.adding(days: 20)
        model.context.insert(yearly)
        model.context.insert(monthly)
        model.context.insert(pot)
        model.context.insert(bill)
        model.save()
        let plan = model.billReserve().plan
        check("S-079 yearly expenses and open bills count, monthly ones don't", plan.total == before.total + 1_800
              && plan.bills.contains { $0.name == "Selftest yearly" && $0.date == today.adding(months: 10) })
        model.markPaid([bill])
        check("S-079 a paid bill is no longer reserved for", model.billReserve().plan.total == before.total + 1_200)

        model.planReserve(into: pot)
        let first = model.billReserve()
        check("S-079 one click plans the transfer from next month", first.transfer?.amount == first.plan.monthly
              && first.transfer?.date == today.monthStart.adding(months: 1) && first.account === pot && first.isUpToDate)
        yearly.amount = 6_000
        model.save()
        check("S-079 it says when the bills have changed", !model.billReserve().isUpToDate)
        model.planReserve(into: pot)
        let second = model.billReserve()
        let transfers = model.fetch(Entry.self).filter { $0.kind == .transfer && $0.toAccount === pot }
        let next = today.monthStart.adding(months: 1)
        check("S-079 changing it leaves one transfer running", second.isUpToDate && transfers.count == 2
              && transfers.reduce(0) { $0 + $1.total(from: next, to: next.adding(days: 27)) } == second.plan.monthly)

        transfers.forEach(model.context.delete)
        [yearly, monthly].forEach(model.context.delete)
        model.context.delete(bill)
        model.context.delete(pot)
        model.settings.reserveAccount = savedAccount
        model.settings.reserveTransfer = savedTransfer
        model.save()
    }

    private static func claims(_ model: AppModel, today: Day) {
        func add(_ title: String, daysAgo: Int) -> Document {
            let bill = Document(title: title, kind: .bill, date: today.adding(days: -daysAgo))
            bill.amount = 240
            bill.paidOn = today
            model.context.insert(bill)
            return bill
        }
        let before = model.claims(today: today).map(\.document)
        let doctor = add("Selftest Arztpraxis", daysAgo: 40), vet = add("Selftest Tierarzt", daysAgo: 40)
        let old = add("Selftest Spital", daysAgo: 6 * 366)
        model.save()
        let found = model.claims(today: today).map(\.document)
        check("S-080 a doctor's bill is found, the vet's and one past 5 years aren't",
              found.count == before.count + 1 && found.contains { $0 === doctor })
        func inAttention() -> Bool { model.needsAttention(today: today).contains { $0.target == .claims } }
        check("S-080 a bill not sent for a month needs attention", inAttention())
        model.markClaimSent(doctor)
        check("S-080 Mark as Sent keeps the day", doctor.claimSentOn == today && model.claimStage(doctor) == .waiting(since: today))
        let paidBefore = model.claimsPaidBack(in: today.year)
        model.finishClaim(doctor, paidBack: 190)
        check("S-080 what was paid back counts, and the bill is done",
              model.claimsPaidBack(in: today.year) == paidBefore + 190 && model.claimStage(doctor) == .done
              && !model.claims(today: today).contains { $0.document === doctor })
        model.reopenClaim(doctor)
        check("S-080 a claim can be opened again", model.claimStage(doctor) == .toSend && model.claimsPaidBack(in: today.year) == paidBefore)
        model.trackClaim(vet)
        check("S-080 any bill can be claimed by hand", model.claims(today: today).contains { $0.document === vet })
        model.nothingToClaim(model.claims(today: today).map(\.document))
        check("S-080 all can be put aside at once", model.claims(today: today).isEmpty && !inAttention())
        model.reopenClaims(before)
        [doctor, vet, old].forEach(model.context.delete)
        model.save()
    }

    private static func entitlements(_ model: AppModel, today: Day) {
        let saved = model.settings.entitlements
        model.settings.entitlements = []
        let baby = Member(name: "Selftest Baby", birthDate: today.adding(days: -30))
        model.context.insert(baby)
        model.save()
        let open = model.openEntitlements(today: today)
        check("S-081 a birth brings up parental leave and allowances, with the child's name",
              open.contains { $0.item == .parentLeave } && open.contains { $0.item == .familyAllowance && $0.detail.contains("Selftest Baby") })
        check("S-081 every item has an official page", Entitlement.allCases.allSatisfy { $0.page?.scheme == "https" })
        model.markChecked(.premiumReduction, today: today)
        check("S-081 Checked takes it away until next year", !model.openEntitlements(today: today).contains { $0.item == .premiumReduction }
              && model.openEntitlements(today: today.adding(months: 12)).contains { $0.item == .premiumReduction })
        model.doesNotApply(.careCredits)
        check("S-081 Doesn't Apply takes it away for good", !model.openEntitlements(today: today.adding(months: 120)).contains { $0.item == .careCredits })
        model.bringBackEntitlements()
        check("S-081 all can be shown again", model.openEntitlements(today: today).count == open.count)
        model.context.delete(baby)
        model.settings.entitlements = saved
        model.save()
    }
}
