import AppKit
import Foundation
import PDFKit
import SwiftData
import KeystoneKit

/// M7's checks: cases and their letters (S-066), and money found (S-067).
extension SelfTest {
    static func runM7(_ model: AppModel) async {
        let today = Day.today
        await cases(model, today: today)
        billsAndOthers(model, today: today)
        moneyFound(model, today: today)
        await inbox(model, today: today)
        for handled in model.handledCases { model.context.delete(handled) }
        model.documentSelection = []
        model.settings.dismissedFindings = []
        model.save()
    }

    /// Undo takes back everything done in one turn of the run loop, which here is the whole test: start anew.
    private static func fresh(_ model: AppModel) { model.undoManager?.removeAllActions() }

    private static func cases(_ model: AppModel, today: Day) async {
        // S-066 A cancellation from the deadline to the confirmation
        let end = today.adding(months: 2)
        let policy = InsurancePolicy(insurer: "Selftest Assekuranz", kind: .householdContents)
        policy.policyNumber = "ST-4711"
        policy.premium = 240
        policy.termEnd = end
        policy.noticeMonths = 1
        model.context.insert(policy)
        model.syncPremium(of: policy, add: true, from: today.adding(months: -3))
        model.save()
        func deadlineShown() -> Bool { model.needsAttention().contains { $0.target == .policy(policy.persistentModelID) } }
        func reminders() -> Int { model.reminderPlan().filter { $0.id.hasPrefix("insurance-\(policy.uuid.uuidString)") }.count }
        check("S-066 the deadline needs attention first", deadlineShown() && reminders() > 0)

        model.cancel(policy)
        check("S-066 Cancel writes the letter with the number and the term's end",
              model.caseSheet?.letter.subject == "Kündigung, Hausratversicherung, Nr. ST-4711"
              && model.caseSheet?.letter.body.contains(Letters.date(end, in: .german)) == true)
        model.caseSheet?.language = .french
        if var draft = model.caseSheet { model.translateSubject(of: &draft); model.caseSheet = draft }
        check("S-066 another language translates the subject", model.caseSheet?.subject == "Assurance ménage")
        model.caseSheet?.senderName = ""
        check("S-066 a letter needs a name and an address", model.markCaseSent() == nil && model.caseSheet?.showErrors == true)
        model.caseSheet?.senderName = "Annika Selftest"
        model.caseSheet?.senderAddress = "Testweg 1\n4000 Basel"
        model.caseSheet?.recipientAddress = "Prüfgasse 2\n3000 Bern"
        let draft = model.saveCaseSheet()
        check("S-066 Save for Later keeps a draft", draft?.stage(today: today) == .draft && model.caseSheet == nil)
        check("S-066 the unsent letter takes the deadline's place", !deadlineShown()
              && model.needsAttention().contains { $0.kind == .followUp } && reminders() > 0)
        model.cancel(policy)
        check("S-066 cancelling again opens the same case", model.caseSheet?.editing == draft?.persistentModelID)

        let documents = model.fetch(Document.self).count
        fresh(model)
        guard let handled = model.markCaseSent(), let letter = handled.letter else {
            check("S-066 Mark as Sent files the letter", false)
            return
        }
        check("S-066 Mark as Sent files the letter", model.filer.exists(letter.path) && letter.kind == .letter
              && model.fetch(Document.self).count == documents + 1)
        let text = PDFDocument(url: model.filer.url(letter.path))?.string ?? ""
        check("S-066 the filed PDF holds the whole letter", text.contains("ST-4711") && text.contains("Prüfgasse 2")
              && text.components(separatedBy: "Annika Selftest").count == 3)
        check("S-066 the address is kept for the next letter", model.settings.letterAddress.hasPrefix("Testweg 1"))
        check("S-066 a sent letter stops the deadline's reminders", reminders() == 0 && !deadlineShown())
        check("S-066 the follow-up is planned", model.reminderPlan().contains { $0.id.hasPrefix("case-\(handled.uuid.uuidString)") })
        model.notice?.undo?()
        check("S-066 Undo takes sending back", handled.sentOn == nil && handled.letter == nil
              && model.fetch(Document.self).count == documents && reminders() > 0)
        model.open(handled)
        model.markCaseSent(on: today.adding(days: -22))
        check("S-066 an overdue answer needs attention", model.needsAttention().contains {
            $0.target == .handled(handled.persistentModelID) && $0.isUrgent
        })

        model.chase(handled)
        check("S-066 the reminder letter names the first one", model.caseSheet?.letter.body.contains(Letters.date(today.adding(days: -22), in: .french)) == true)
        model.markCaseSent()
        check("S-066 a reminder starts the wait again", handled.stage(today: today) == .waiting && handled.reminder != nil
              && handled.firstSentOn == today.adding(days: -22) && handled.letter != nil)

        let answer = Document(title: "Selftest confirmation", kind: .letter, date: today)
        answer.sender = "Selftest Assekuranz AG"
        model.context.insert(answer)
        model.save()
        check("S-066 a new paper from them is offered as the answer", model.possibleAnswer(to: handled) === answer)
        handled.answer = answer
        fresh(model)
        model.settle(handled, end: end)
        check("S-066 their confirmation ends the policy and its premium", !policy.renews && policy.termEnd == end
              && policy.premiumEntry?.endDate == end && !handled.isOpen)
        model.notice?.undo?()
        check("S-066 Undo brings the policy back", policy.renews && policy.premiumEntry?.endDate == nil && handled.isOpen)
        fresh(model)
        model.closeCase(handled)
        check("S-066 closed without a result, the deadline counts again", reminders() > 0)
        let count = model.handledCases.count, filed = handled.letter
        fresh(model)
        model.delete(handled)
        check("S-066 Delete removes the case", model.handledCases.count == count - 1)
        model.notice?.undo?()
        check("S-066 Undo brings the case back with its letter", model.handledCases.contains { $0.policy === policy && $0.letter === filed })
        let entry = policy.premiumEntry
        model.context.delete(policy)
        if let entry { model.context.delete(entry) }
        model.context.delete(answer)
        for document in model.fetch(Document.self) where document.sender.hasPrefix("Selftest Assekuranz") { model.context.delete(document) }
        model.save()
    }

    private static func billsAndOthers(_ model: AppModel, today: Day) {
        let bill = Document(title: "Selftest roof repair", kind: .bill, date: today)
        bill.sender = "Selftest Dach GmbH"
        bill.amount = 900
        bill.dueDate = today.adding(days: 10)
        model.context.insert(bill)
        model.syncExpense(of: bill, add: true, category: "Bills")
        model.save()
        model.handle(bill, as: .instalments)
        model.caseSheet?.parts = 3
        check("S-066 instalments are asked for with the bill's amount", model.caseSheet?.letter.body.contains("3 monatlichen Raten") == true)
        guard let handled = model.saveCaseSheet() else { return check("S-066 the instalment case is saved", false) }
        fresh(model)
        model.settle(handled)
        check("S-066 agreeing splits the bill and its expenses", bill.instalments.count == 3 && bill.amountLeft == 900
              && bill.expense == nil && bill.instalments.allSatisfy { $0.expense?.amount == 300 })
        model.notice?.undo?()
        check("S-066 Undo makes it one bill again", bill.instalments.isEmpty && bill.expense?.amount == 900)
        if let expense = bill.expense { model.context.delete(expense) }
        model.context.delete(bill)
        model.save()

        let warranty = Warranty(item: "Selftest kettle", purchased: today.adding(months: -3))
        warranty.store = "Selftest Shop"
        model.context.insert(warranty)
        model.save()
        model.claim(on: warranty)
        check("S-066 a warranty claim names the item and the shop", model.caseSheet?.letter.body.contains("Selftest kettle") == true
              && model.caseSheet?.recipient == "Selftest Shop")
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("keystone-selftest-letter"))
        if let draft = model.caseSheet { model.copyLetter(draft, to: pasteboard) }
        check("S-066 Copy Text holds the letter", pasteboard.string(forType: .string)?.hasPrefix("Mängelrüge") == true)
        model.askForMoreTaxTime()
        check("S-066 more time is asked for last year's return", model.caseSheet?.subject == String(today.year - 1))
        model.caseSheet = nil
        model.context.delete(warranty)
        model.save()
    }

    private static func moneyFound(_ model: AppModel, today: Day) {
        // S-067 Each finding appears, can be acted on, and can be put away
        var mine: [Entry] = []
        func add(_ summary: String, _ amount: Decimal, _ date: Day, category: String = "Other", reference: String? = nil) {
            let entry = Entry(summary: summary, category: category, amount: amount, kind: .expense, date: date)
            entry.bankReference = reference
            model.context.insert(entry)
            mine.append(entry)
        }
        let warranty = Warranty(item: "Selftest oven", purchased: today.adding(months: -6))
        warranty.store = "Selftest Herd AG"
        model.context.insert(warranty)
        add("Selftest oven repair", 180, today.adding(days: -9))
        for month in 1...4 { add("SELFABO \(month)", 12, today.adding(days: 3).adding(months: -month), reference: "abo\(month)") }
        add("Selfladen Basel", 75, today.adding(days: -5), reference: "a1")
        add("Selfladen Basel", 75, today.adding(days: -4), reference: "a2")
        add("Spende Selftest", 200, today.adding(days: -2))
        model.save()
        func found(_ kind: MoneyFinding.Kind, _ text: String) -> MoneyFinding? {
            model.moneyFound().first { $0.kind == kind && $0.title.localizedCaseInsensitiveContains(text) }
        }
        check("S-067 a charge nobody planned is found", found(.regular, "SELFABO")?.amount == 144)
        check("S-067 a double charge is found once", model.moneyFound().filter { $0.kind == .chargedTwice && $0.title.contains("Selfladen") }.count == 1)
        check("S-067 a donation under Other is found", found(.deduction, "Spende Selftest") != nil)
        check("S-067 a repair under warranty is found", found(.repair, "oven")?.amount == 180)

        if let deduction = found(.deduction, "Spende Selftest") {
            fresh(model)
            model.act(on: deduction)
            check("S-067 Move puts the donation in its category", found(.deduction, "Spende Selftest") == nil)
            model.notice?.undo?()
            check("S-067 Undo moves it back", found(.deduction, "Spende Selftest") != nil)
        }
        if let repair = found(.repair, "oven") {
            model.act(on: repair)
            check("S-067 acting on a repair asks the shop for the money", model.caseSheet?.recipient == "Selftest Herd AG"
                  && model.caseSheet?.paid == 180)
            model.saveCaseSheet()
            check("S-067 what has a case isn't shown again", found(.repair, "oven") == nil)
        }
        if let abo = found(.regular, "SELFABO") {
            fresh(model)
            model.dismiss(abo)
            check("S-067 Not a Problem puts it away", found(.regular, "SELFABO") == nil)
            model.notice?.undo?()
            check("S-067 Undo shows it again", found(.regular, "SELFABO") != nil)
        }
        mine.forEach(model.context.delete)
        model.context.delete(warranty)
        model.save()
        check("S-066 a case outlives the warranty it was about", model.handledCases.contains { $0.recipient == "Selftest Herd AG" && $0.warranty == nil })
    }
}
