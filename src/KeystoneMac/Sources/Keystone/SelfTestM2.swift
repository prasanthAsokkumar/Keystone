import Foundation
import SwiftData
import KeystoneKit

/// M2's checks, one block per story, after M1's.
extension SelfTest {
    static func runM2(_ model: AppModel) async {
        // S-010 Places and tabs
        check("S-010 the sidebar has twelve places", SidebarItem.allCases.count == 12)
        let shortcuts = SidebarItem.allCases.map { "\($0.shortcut.key.character)\($0.shortcut.modifiers.rawValue)" }
        check("S-010 every place has its own Go shortcut", Set(shortcuts).count == shortcuts.count)
        model.show(.assets)
        model.sidebar = .overview
        model.sidebar = .debtsAndAssets
        check("S-010 a place reopens the tab used last", model.tab(of: .debtsAndAssets) == .assets)
        model.stepTab(by: 1)
        check("S-010 Next Tab steps to the next tab", model.tab(of: .debtsAndAssets) == .netWorth)
        model.stepTab(by: 1)
        check("S-010 Next Tab goes round", model.tab(of: .debtsAndAssets) == .debts)
        model.sidebar = .documents
        check("S-010 a place without tabs has nothing to step", !model.hasTabs)
        model.sidebar = .overview

        // S-011 File a document
        check("S-011 test runs file into /tmp, never ~/Documents", model.documentsRoot.path.hasPrefix("/tmp") || model.documentsRoot.path.hasPrefix("/private/tmp"))
        let scan = FileManager.default.temporaryDirectory.appending(path: "Dentist invoice.PDF")
        try? Data("self-test dentist \(UUID())".utf8).write(to: scan)
        model.receive(files: [scan])
        check("S-011 a dropped file opens the form with the file attached", model.documentForm?.file == scan && model.sidebar == .documents)
        check("S-011 the title starts as the file name", model.documentForm?.title == "Dentist invoice")
        let anna = Member(name: "Anna")
        model.context.insert(anna)
        model.documentForm?.member = anna.persistentModelID
        model.documentForm?.kind = .bill
        model.documentForm?.sender = "Zahnarzt"
        model.documentForm?.date = Day(2026, 3, 4).date()
        model.documentForm?.amountText = "340"
        let filed = model.saveDocumentForm()
        check("S-011 the document is filed as Member/Year/Type/Date Title", filed?.path == "Anna/2026/Bills/2026-03-04 Dentist invoice.pdf",
              filed?.path ?? "nil")
        check("S-011 the file is copied into the documents folder", filed.map { model.filer.exists($0.path) } == true)
        check("S-011 the original file stays where it was", FileManager.default.fileExists(atPath: scan.path))
        model.receive(files: [scan])
        model.documentForm?.kind = .bill
        model.documentForm?.member = anna.persistentModelID
        model.documentForm?.date = Day(2026, 3, 4).date()
        let again = model.saveDocumentForm()
        check("S-011 a name clash gets a number", again?.path == "Anna/2026/Bills/2026-03-04 Dentist invoice (2).pdf", again?.path ?? "nil")
        if let filed {
            let path = filed.path
            model.delete([filed])
            check("S-011 a deleted document's file goes to Deleted/", model.filer.exists("Deleted/2026-03-04 Dentist invoice.pdf") && !model.filer.exists(path))
            model.notice?.undo?()
            let back = model.fetch(Document.self).first { $0.path == path }
            check("S-011 Undo brings the document and its file back", back != nil && model.filer.exists(path))
        }
        if let again { model.delete([again]) }
        model.notice = nil
        try? FileManager.default.removeItem(at: scan)

        // S-012 Mark a bill paid and add it to expenses
        model.newDocument()
        model.documentForm?.title = "Plumber"
        model.documentForm?.kind = .invoice
        model.documentForm?.amountText = "480.50"
        model.documentForm?.hasDue = true
        model.documentForm?.dueDate = Day(2027, 1, 15).date()
        model.documentForm?.addToExpenses = true
        model.documentForm?.category = "other"
        let bill = model.saveDocumentForm()
        let expense = bill?.expense
        check("S-012 Add to Expenses makes one expense on the due date",
              expense?.date == Day(2027, 1, 15) && expense?.amount == Decimal(string: "480.50") && expense?.recurrence == .oneTime && expense?.kind == .expense)
        check("S-012 the expense is in the bill's category", expense?.category == "Other", expense?.category ?? "nil")
        if let bill {
            model.markPaid([bill], on: Day(2027, 1, 10))
            check("S-012 Mark Paid ticks the bill off", bill.paidOn == Day(2027, 1, 10) && !bill.isOpenBill)
            check("S-012 paying the bill keeps its expense", bill.expense != nil && model.fetch(Entry.self).contains { $0.summary == "Plumber" })
            model.notice?.undo?()
            check("S-012 Undo unticks it", bill.paidOn == nil)
            model.edit(bill)
            model.documentForm?.addToExpenses = false
            model.saveDocumentForm()
            check("S-012 turning Add to Expenses off removes the expense", bill.expense == nil && !model.fetch(Entry.self).contains { $0.summary == "Plumber" })
            model.delete([bill])
            model.notice = nil
        }

        // S-013 Pay a bill in instalments
        model.newDocument()
        model.documentForm?.title = "Tax bill 2026"
        model.documentForm?.kind = .bill
        model.documentForm?.amountText = "1000"
        model.documentForm?.hasDue = true
        model.documentForm?.dueDate = Day(2027, 1, 31).date()
        model.documentForm?.inParts = true
        model.documentForm?.partCount = 3
        model.documentForm?.splitParts()
        check("S-013 Split makes equal parts in 5 centimes, the last takes the rest",
              model.documentForm?.parts.map(\.amountText) == ["333.30", "333.30", "333.40"], "\(model.documentForm?.parts.map(\.amountText) ?? [])")
        model.documentForm?.parts[2].amountText = "300"
        check("S-013 parts that don't add up are refused", model.documentForm?.partsError != nil)
        model.documentForm?.parts[2].amountText = "333.40"
        model.documentForm?.addToExpenses = true
        let taxBill = model.saveDocumentForm()
        if let taxBill {
            check("S-013 each part has its own expense, replacing the bill's one",
                  taxBill.expense == nil && taxBill.instalments.allSatisfy { $0.expense?.amount == $0.amount && $0.expense?.date == $0.dueDate })
            check("S-013 the open bill uses the next due date and amount left",
                  taxBill.nextDueDate == Day(2027, 1, 31) && taxBill.amountLeft == 1000 && taxBill.nextAmount == Decimal(string: "333.30"))
            model.markPaid([taxBill], on: Day(2027, 1, 30))
            check("S-013 Mark Paid ticks off the next part only", !taxBill.isPaid && taxBill.nextDueDate == Day(2027, 2, 28)
                  && taxBill.amountLeft == Decimal(string: "666.70"))
            model.markPaid([taxBill], on: Day(2027, 2, 27))
            // Each tick is its own click in the app. Here no event comes between them, so the undo manager
            // would group them; start the last one with a clean undo stack instead.
            model.undoManager?.removeAllActions()
            model.markPaid([taxBill], on: Day(2027, 3, 30))
            check("S-013 the bill is paid with its last part", taxBill.isPaid && taxBill.paidOn == Day(2027, 3, 30) && taxBill.amountLeft == 0)
            model.notice?.undo?()
            check("S-013 Undo unticks the last part and the bill", !taxBill.isPaid && taxBill.amountLeft == Decimal(string: "333.40"),
                  "paid \(taxBill.isPaid) left \(taxBill.amountLeft) parts \(taxBill.partsInOrder.map { $0.paidOn?.iso ?? "-" })")
            let expenses = taxBill.instalments.compactMap(\.expense)
            model.delete([taxBill])
            expenses.forEach(model.context.delete)
            model.save()
            model.notice = nil
        }

        // S-014 Add many documents at once and skip duplicates
        let folder = FileManager.default.temporaryDirectory.appending(path: "keystone-bulk-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func write(_ name: String, _ text: String) -> URL {
            let url = folder.appending(path: name)
            try? Data(text.utf8).write(to: url)
            return url
        }
        let first = write("2026-04-01 Rechnung Garage.pdf", "garage \(UUID())")
        model.receive(files: [first])
        let garage = model.saveDocumentForm()
        check("S-014 one file guesses type, date and title from its name",
              garage?.kind == .bill && garage?.date == Day(2026, 4, 1) && garage?.title == "Rechnung Garage", garage?.title ?? "nil")
        let copy = folder.appending(path: "scan copy.pdf")
        try? FileManager.default.copyItem(at: first, to: copy)
        let fresh = write("Lohnabrechnung März.pdf", "salary \(UUID())")
        let freshAgain = folder.appending(path: "Lohnabrechnung März (1).pdf")
        try? FileManager.default.copyItem(at: fresh, to: freshAgain)
        model.receive(files: [copy, fresh, freshAgain])
        let rows = model.bulkImport?.rows ?? []
        check("S-014 several files open the list", rows.count == 3 && model.isFormOpen == false)
        check("S-014 a file already filed arrives unticked as the same file",
              rows.first?.duplicate?.match == .sameFile && rows.first?.include == false)
        check("S-014 a new file arrives ticked with its guessed type", rows.dropFirst().first?.include == true && rows.dropFirst().first?.draft.kind == .payslip)
        check("S-014 the same file twice in one drop is ticked once", rows.last?.include == false && rows.last?.repeatOf != nil)
        let before = model.fetch(Document.self).count
        let filedCount = model.saveBulkImport()
        check("S-014 only the ticked files are filed", filedCount == 1 && model.fetch(Document.self).count == before + 1 && model.bulkImport == nil)
        model.delete(model.fetch(Document.self).filter { $0.title.hasPrefix("Lohnabrechnung") || $0.title == "Rechnung Garage" })
        model.notice = nil
        try? FileManager.default.removeItem(at: folder)
    }
}
