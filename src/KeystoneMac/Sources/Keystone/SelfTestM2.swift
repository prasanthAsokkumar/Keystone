import AppKit
import Foundation
import PDFKit
import SwiftData
import KeystoneKit

/// M2's checks, one block per story, after M1's.
extension SelfTest {
    static func runM2(_ model: AppModel) async {
        // S-010 Places and tabs
        check("S-010 the sidebar has sixteen places", SidebarItem.allCases.count == 16)
        let shortcuts = SidebarItem.allCases.map { "\($0.shortcut.key.character)\($0.shortcut.modifiers.rawValue)" }
        check("S-010 every place has its own Go shortcut", Set(shortcuts).count == shortcuts.count)
        model.show(.dates)
        model.sidebar = .overview
        model.sidebar = .contracts
        check("S-010 a place reopens the tab used last", model.tab(of: .contracts) == .dates)
        model.stepTab(by: 1)
        check("S-010 Next Tab steps to the next tab", model.tab(of: .contracts) == .warranties)
        model.stepTab(by: 1)
        check("S-010 Next Tab goes round", model.tab(of: .contracts) == .contracts)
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

        // S-015 Read a Swiss QR-bill (the Swiss Payment Standards' example bill)
        let payload = """
            SPC\n0200\n1\nCH4431999123000889012\nS\nRobert Schneider AG\nRue du Lac\n1268\n2501\nBiel\nCH\n\n\n\n\n\n\n\n\
            1949.75\nCHF\nS\nPia-Maria Rutschmann-Schnyder\nGrosse Marktgasse\n28\n9400\nRorschach\nCH\nQRR\n\
            210000000003139471430009017\nAuftrag vom 15.06.2020\nEPD\n//S1/10/10201409/11/200701/40/0:30
            """
        let qrFolder = FileManager.default.temporaryDirectory.appending(path: "keystone-qr-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: qrFolder, withIntermediateDirectories: true)
        let png = qrFolder.appending(path: "scan.png")
        let pdf = qrFolder.appending(path: "Rechnung.pdf")
        if let image = QrBillScanner.image(of: payload) {
            let rep = NSBitmapImageRep(cgImage: image)
            try? rep.representation(using: .png, properties: [:])?.write(to: png)
            if let page = PDFPage(image: NSImage(cgImage: image, size: NSSize(width: 400, height: 400))) {
                let document = PDFDocument()
                document.insert(page, at: 0)
                document.write(to: pdf)
            }
        }
        model.receive(files: [png])
        await model.qrReading?.value
        let form = model.documentForm
        check("S-015 a QR-bill photo fills amount, payee, IBAN and reference",
              form?.amount == Decimal(string: "1949.75") && form?.sender == "Robert Schneider AG"
              && form?.paymentIban == "CH4431999123000889012" && form?.paymentReference == "210000000003139471430009017",
              "\(form?.amountText ?? "") \(form?.sender ?? "") \(form?.paymentIban ?? "")")
        check("S-015 the Swico terms give the due date", form?.hasDue == true && form.map { Day($0.dueDate) } == Day(2020, 7, 31))
        model.closeForms()
        model.receive(files: [pdf])
        await model.qrReading?.value
        check("S-015 a QR-bill in a PDF is read too", model.documentForm?.amount == Decimal(string: "1949.75"))
        model.documentForm?.title = "Schneider"
        let qrBill = model.saveDocumentForm()
        check("S-015 the IBAN and reference are kept with the bill", qrBill?.paymentReference == "210000000003139471430009017")
        model.receive(files: [png, pdf])
        await model.qrReading?.value
        check("S-015 a bill filed before is found by its QR reference",
              model.bulkImport?.rows.first?.duplicate?.match == .sameBill && model.bulkImport?.rows.first?.include == false)
        model.bulkImport = nil
        if let qrBill { model.delete([qrBill]) }
        model.notice = nil
        try? FileManager.default.removeItem(at: qrFolder)

        // S-016 Find a document
        let note = FileManager.default.temporaryDirectory.appending(path: "Gym.txt")
        try? Data("Kündigung Fitnessabo per Ende Jahr \(UUID())".utf8).write(to: note)
        model.receive(files: [note])
        model.documentForm?.kind = .letter
        model.documentForm?.date = Day(2021, 5, 1).date()
        let gym = model.saveDocumentForm()
        await model.textReading?.value
        check("S-016 the file's words are read for search", gym?.text.contains("Fitnessabo") == true)
        if let gym {
            let row = DocumentRow(gym, filer: model.filer)
            var filter = DocumentFilter()
            filter.text = "fitnessabo ende"
            check("S-016 search finds words inside the file", filter.matches(row))
            filter.text = "fitnessabo zürich"
            check("S-016 every word must match", !filter.matches(row))
            filter = DocumentFilter(status: .pastKeeping)
            check("S-016 a letter from 2021 is past its keeping time", filter.matches(row))
            filter = DocumentFilter(kind: .bill)
            check("S-016 the type filter leaves other types out", !filter.matches(row))
            let mine = Document(title: "Selftest mine", kind: .bill, date: .today), other = Document(title: "Selftest other", kind: .bill, date: .today)
            mine.amount = 120
            other.amount = 4_000
            [mine, other].forEach(model.context.insert)
            let rows = [mine, other, gym].map { DocumentRow($0, filer: model.filer) }
            filter = DocumentFilter(text: "mine")
            check("S-016 the amount to pay follows the filters", filter.headline(rows.filter(filter.matches)).contains(Money.exact(120))
                  && DocumentFilter().headline(rows).contains(Money.exact(4_120)), filter.headline(rows.filter(filter.matches)))
            filter = DocumentFilter(kind: .letter)
            check("S-016 says when nothing in the selection is to pay", filter.headline(rows.filter(filter.matches)) == String(localized: "Nothing to pay in this selection"))
            [mine, other].forEach(model.context.delete)
            model.delete([gym])
            model.notice = nil
        }
        try? FileManager.default.removeItem(at: note)

        // S-017 Add an insurance policy and see when to cancel
        model.newPolicy()
        check("S-017 a new health policy has a 1-month notice period", model.insuranceForm?.noticeMonths == 1 && model.sidebar == .insurance)
        model.insuranceForm?.insurer = "Sanitas"
        model.insuranceForm?.premiumText = "389.20"
        model.insuranceForm?.termEnd = Day(Day.today.year + 1, 12, 31).date()
        check("S-017 the form shows the cancel-by date", model.insuranceForm?.cancelByLine?.contains(Formats.date(Day(Day.today.year + 1, 11, 30))) == true,
              model.insuranceForm?.cancelByLine ?? "nil")
        model.insuranceForm?.addPremium = true
        model.insuranceForm?.premiumStart = Day(2027, 1, 1).date()
        let health = model.saveInsuranceForm()
        check("S-017 the policy is saved", health?.insurer == "Sanitas" && health?.premium == Decimal(string: "389.20"))
        let premium = health?.premiumEntry
        check("S-017 the premium is a repeating expense in Health insurance",
              premium?.recurrence == .monthly && premium?.category == "Health insurance" && premium?.amount == Decimal(string: "389.20")
              && premium?.date == Day(2027, 1, 1))
        if let health {
            model.edit(health)
            model.insuranceForm?.kind = .car
            model.insuranceForm?.premiumRecurrence = .yearly
            model.saveInsuranceForm()
            check("S-017 another kind's premium goes to Other insurance", health.premiumEntry?.category == "Other insurance"
                  && health.premiumEntry?.recurrence == .yearly)
            let entry = health.premiumEntry
            model.delete([health])
            check("S-017 deleting a policy keeps its premium entry", entry.map { e in model.fetch(Entry.self).contains { $0 === e } } == true)
            model.notice?.undo?()
            check("S-017 Undo brings the policy back", model.policies.contains { $0.insurer == "Sanitas" })
            model.delete(model.policies.filter { $0.insurer == "Sanitas" })
            if let entry { model.context.delete(entry) }
            model.save()
            model.notice = nil
        }

        // S-019 Check which common insurances are missing
        model.setCover(.legalProtection, hidden: true)
        check("S-019 “doesn’t apply” is remembered", model.settings.hiddenCover.contains(InsuranceKind.legalProtection.rawValue))
        model.notice?.undo?()
        check("S-019 Undo shows it again", !model.settings.hiddenCover.contains(InsuranceKind.legalProtection.rawValue))
        model.notice = nil
        model.newPolicy(kind: .legalProtection, member: nil)
        check("S-019 + opens a policy of that kind", model.insuranceForm?.kind == .legalProtection)
        model.insuranceForm = nil
    
        // S-020 Add a contract with its notice deadline
        model.newContract(kind: .gym)
        check("S-020 a new gym contract opens on Contracts with 1 month's notice",
              model.contractForm?.noticeMonths == 1 && model.sidebar == .contracts && model.tab(of: .contracts) == .contracts)
        model.contractForm?.provider = "Selftest Gym"
        model.contractForm?.costText = "79"
        model.contractForm?.termEnd = Day(Day.today.year + 1, 8, 31).date()
        check("S-020 the form shows the cancel-by date", model.contractForm?.cancelByLine?.contains(Formats.date(Day(Day.today.year + 1, 7, 31))) == true,
              model.contractForm?.cancelByLine ?? "nil")
        model.contractForm?.addCost = true
        let contract = model.saveContractForm()
        check("S-020 the contract is saved with its cost as a monthly expense",
              contract?.provider == "Selftest Gym" && contract?.costEntry?.recurrence == .monthly && contract?.costEntry?.category == "Subscriptions")
        check("S-020 its deadline is listed with insurance deadlines",
              model.deadlinesNextYear().contains { $0.item.title == "Selftest Gym" }
              && model.policies.filter { $0.nextDeadline(today: .today).map { $0.cancelBy <= Day.today.adding(months: 12) } ?? false }
                .allSatisfy { policy in model.deadlinesNextYear().contains { $0.item.title == policy.insurer } })
        if let contract {
            model.edit(contract)
            model.contractForm?.hasTermEnd = false
            check("S-020 without a term end it can be cancelled any time", model.contractForm?.cancelByLine?.contains("any time") == true)
            model.contractForm = nil
            let entry = contract.costEntry
            model.delete([contract])
            model.notice?.undo?()
            check("S-020 Undo brings a deleted contract back", model.contracts.contains { $0.provider == "Selftest Gym" })
            model.delete(model.contracts.filter { $0.provider == "Selftest Gym" })
            if let entry { model.context.delete(entry) }
            model.save()
            model.notice = nil
        }
    
        // S-021 Add an important date
        model.newDate(kind: .tyres)
        check("S-021 tyres repeat every 6 months and open on Important Dates",
              model.dateForm?.repeatMonths == 6 && model.tab(of: .contracts) == .dates)
        model.dateForm?.date = Day.today.adding(months: -2).date()
        let tyres = model.saveDateForm()
        check("S-021 an empty title takes the type's name", tyres?.title == String(localized: ImportantDateKind.tyres.title))
        check("S-021 a passed repeating date shows its next time",
              tyres.map { $0.next(today: .today) == Day.today.adding(months: 4) } == true)
        if let tyres {
            model.delete([tyres])
            model.notice = nil
        }
    
        // S-022 Add a warranty with its receipt
        let receiptDoc = model.fetch(Document.self).first { [.bill, .invoice].contains($0.kind) }
        model.newWarranty(receipt: receiptDoc)
        check("S-022 a warranty from a receipt opens on Warranties with 24 months",
              model.warrantyForm?.months == 24 && model.tab(of: .contracts) == .warranties
              && (receiptDoc == nil || model.warrantyForm?.receipt == receiptDoc?.persistentModelID))
        model.warrantyForm?.item = "Selftest kettle"
        model.warrantyForm?.purchased = Day(2026, 2, 28).date()
        let kettle = model.saveWarrantyForm()
        check("S-022 covered until purchase + 24 months", kettle?.until == Day(2028, 2, 28))
        check("S-022 the receipt stays linked", kettle?.receipt === receiptDoc)
        if let kettle {
            model.delete([kettle])
            model.notice = nil
        }
    
        // S-023 Add a debt and see when it's paid off
        let monthlyBefore = model.ledger().summary.recurringMonthlyExpenses
        model.newDebt()
        check("S-023 Add Debt opens on Debts", model.sidebar == .debts)
        model.debtForm?.name = "Selftest loan"
        model.debtForm?.balanceText = "1200"
        model.debtForm?.paymentText = "400"
        model.debtForm?.start = Day.today.date()
        model.debtForm?.firstPayment = Day.today.adding(days: 10).date()
        check("S-023 the form shows when it is paid off", model.debtForm?.planLine?.contains(Formats.date(Day.today.adding(days: 10).adding(months: 2))) == true,
              model.debtForm?.planLine ?? "nil")
        let loan = model.saveDebtForm()
        check("S-023 the debt is saved with three payments", loan?.plan.steps.count == 3 && loan?.plan.paysOff == true)
        check("S-023 its payments count in how long the money lasts",
              model.ledger().summary.recurringMonthlyExpenses == monthlyBefore + 400, "\(monthlyBefore) → \(model.ledger().summary.recurringMonthlyExpenses)")
        if let loan {
            model.delete([loan])
            model.notice?.undo?()
            check("S-023 Undo brings a deleted debt back", model.debts.contains { $0.name == "Selftest loan" })
            model.delete(model.debts.filter { $0.name == "Selftest loan" })
            model.notice = nil
        }
    
        // S-024 Pay extra or borrow more on a debt
        let start = Day.today.adding(days: -1)
        let family = Debt(name: "Selftest family", balance: 1_000, start: start)
        family.monthlyPayment = 500
        family.firstPayment = start.adding(months: 1)
        model.context.insert(family)
        model.save()
        let plannedEnd = family.plan.payoffDate
        model.addPayment(to: family, amount: 500, on: .today, borrowed: false)
        check("S-024 an extra payment ends the debt sooner", family.plan.payoffDate.map { $0 < plannedEnd! } == true,
              "\(String(describing: plannedEnd)) → \(String(describing: family.plan.payoffDate))")
        model.undoManager?.removeAllActions()
        model.addPayment(to: family, amount: 2_000, on: .today, borrowed: true)
        check("S-024 borrowing more grows the debt", family.plan.owed(on: .today) == 2_500 && family.terms.totalBorrowed == 3_000)
        check("S-024 borrowed money comes in as income that isn't earnings",
              model.ledger().records.contains { $0.isBorrowing && $0.amount == 2_000 })
        model.notice?.undo?()
        check("S-024 Undo takes the borrowing back", family.payments.count == 1)
        model.delete([family])
        model.notice = nil
    
        // S-025 Add an asset and record its value
        model.newAsset(kind: .fund)
        check("S-025 Add Asset opens on Assets", model.sidebar == .assets)
        model.assetForm?.name = "Selftest ETF"
        model.assetForm?.valueText = "10000"
        model.assetForm?.valueDate = Day.today.adding(years: -2).date()
        model.assetForm?.unitLines = [.init(date: Day.today.adding(years: -2).date(), unitsText: "50"),
                                      .init(date: Day.today.adding(months: 3).date(), unitsText: "10")]
        let etf = model.saveAssetForm()
        check("S-025 the asset is saved with its value and units", etf?.values.count == 1 && etf?.units(on: .today) == 50)
        if let etf {
            check("S-025 an old value asks for an update", AssetValues.isStale(lastDate: etf.latest?.date, today: .today))
            model.record(12_000, on: .today, for: etf)
            model.record(12_500, on: .today, for: etf)
            check("S-025 one value per day, with the change since the last", etf.values.count == 2 && AssetValues.change(etf.valueLines) == 2_500)
            model.delete([etf])
            model.notice?.undo?()
            check("S-025 Undo brings an asset back with its values", model.assets.first { $0.name == "Selftest ETF" }?.values.count == 2)
            model.delete(model.assets.filter { $0.name == "Selftest ETF" })
            model.notice = nil
        }
    
        // S-027 Add a pension account and a yearly statement
        let savingsBefore = model.retirementSavings()
        model.newPensionAccount(pillar: .pillar3a)
        check("S-027 Add Pension Account opens on Retirement", model.sidebar == .retirement && model.tab(of: .retirement) == .pensionAccounts)
        model.pensionForm?.name = "Selftest 3a"
        if let account = model.savePensionForm() {
            model.edit(account)
            model.newStatement(for: account)
            check("S-027 a statement opens over its account", model.statementForm != nil && model.pensionForm?.editing == account.persistentModelID)
            model.statementForm?.balanceText = "1000"
            model.statementForm?.date = Day(Day.today.year - 1, 1, 1).date()
            model.saveStatementForm()
            model.newStatement(for: account)
            model.statementForm?.balanceText = "7000"
            check("S-027 the next statement starts a year after the last", model.statementForm?.date == Day(Day.today.year, 1, 1).date())
            model.saveStatementForm()
            check("S-027 back on the account after saving", model.statementForm == nil && model.pensionForm != nil)
            check("S-027 retirement savings total the latest statement of each account",
                  model.retirementSavings() == savingsBefore + 7000, "\(savingsBefore) → \(model.retirementSavings())")
            model.closeForms()
            model.delete([account])
            model.notice?.undo?()
            check("S-027 Undo brings an account back with its statements", model.pensionAccounts.first { $0.name == "Selftest 3a" }?.statements.count == 2)
            model.delete(model.pensionAccounts.filter { $0.name == "Selftest 3a" })
            model.notice = nil
        }
    
        // S-026 See net worth over two years
        let worth = model.netWorthSeries()
        let ledgerNow = model.ledger()
        let expected = ledgerNow.cashToday + model.retirementSavings() + model.assetsWorth(on: .today)
            - model.debts.reduce(Decimal(0)) { $0 + (Day.today < $1.start ? 0 : $1.plan.owed(on: .today)) }
        check("S-026 net worth = cash + retirement savings + assets − debts", worth.last?.total == expected,
              "\(String(describing: worth.last?.total)) vs \(expected)")
        check("S-026 24 points over two years", worth.count == 24 && worth.last?.date == .today)
    
        // S-028 Track pillar 3a against the limit
        let probe = Member(name: "Selftest Person")
        model.context.insert(probe)
        let fund = PensionAccount(name: "Selftest fund", pillar: .pensionFund)
        fund.member = probe
        model.context.insert(fund)
        let threeA = Entry(summary: "Selftest 3a", amount: 600, kind: .expense, date: Day(Day.today.year, 1, 27))
        threeA.recurrence = .monthly
        threeA.category = SwissPension.pillar3aCategory
        threeA.member = probe
        model.context.insert(threeA)
        model.save()
        let year = model.pillar3aYear().first { $0.member === probe }
        check("S-028 the limit with a pension fund", year?.limit == SwissPension.pillar3aLimit(year: Day.today.year, hasPensionFund: true))
        check("S-028 paid and planned add up to 12 payments", year.map { $0.paid + $0.planned == 7_200 } == true)
        let monthEnd = Day(2027, 3, 28)
        check("S-028 a suggestion only in a month's last days", model.monthEndPillar3a(today: Day(2027, 3, 10)) == nil
              && (model.monthEndPillar3a(today: monthEnd) == nil || model.monthEndPillar3a(today: monthEnd)!.amount > 0))
        model.context.delete(threeA)
        model.context.delete(fund)
        model.context.delete(probe)
        model.save()

        // S-030 Savings goals
        model.newEmergencyFund()
        let living = model.ledger().summary.livingCostsPerMonth
        check("S-030 the emergency fund is 3 months of living costs",
              model.goalForm?.target == GoalProgress.emergencyFund(livingCostsPerMonth: living))
        let holdings = Account(name: "Selftest goal account", kind: .savings, order: 99)
        model.context.insert(holdings)
        model.save()
        model.goalForm = GoalDraft(name: "Selftest goal", target: 1_200)
        model.goalForm?.hasDate = true
        model.goalForm?.targetDate = Day.today.monthStart.adding(months: 6).date()
        model.goalForm?.account = holdings.persistentModelID
        let goal = model.saveGoalForm()
        let progress = goal.map { model.progress(of: $0) }
        check("S-030 monthly needed is what is left over the months left", progress?.monthlyNeeded == 200)
        let transfer = goal.flatMap { model.planTransfer(for: $0) }
        check("S-030 one click adds a monthly transfer to the goal's account",
              transfer?.kind == .transfer && transfer?.recurrence == .monthly && transfer?.amount == 200
              && transfer?.toAccount === holdings && goal.map { !model.canPlanTransfer(for: $0, progress: model.progress(of: $0)) } == true)
        model.undoManager?.removeAllActions()
        if let goal { model.delete([goal]) }
        if let transfer { model.context.delete(transfer) }
        model.context.delete(holdings)
        model.save()
        model.undoManager?.removeAllActions()

        // S-031 Taxes in one place
        model.taxYear = Day.today.year
        let board = NSPasteboard(name: NSPasteboard.Name("ch.keystone.native.selftest"))
        model.copyTaxSummary(to: board)
        let summary = board.string(forType: .string) ?? ""
        check("S-031 Copy Summary puts the year as plain text on the clipboard",
              summary.hasPrefix(model.taxYearReport(Day.today.year).title) && summary.contains(String(localized: "Income")))
        board.releaseGlobally()
        model.notice = nil

        // S-032 Tax estimate
        let taxYear = Day.today.year
        let savedRate = model.settings.taxRate, savedAssessments = model.settings.taxAssessments
        let savedCommune = model.settings.taxCommune, savedAddress = model.settings.letterAddress
        model.settings.letterAddress = ""
        model.settings.taxCommune = 0
        model.setTaxRate(nil)
        model.setTaxAssessment(nil, for: taxYear)
        model.setTaxAssessment(nil, for: taxYear - 1)
        let lastTaxable = model.taxable(taxYear - 1), thisTaxable = model.taxable(taxYear)
        model.setTaxAssessment(lastTaxable > 0 ? lastTaxable / 10 : nil, for: taxYear - 1)
        model.setTaxRate(10)
        let estimate = model.taxEstimate(taxYear)
        var tenth = thisTaxable / 10, expectedTotal = Decimal()
        NSDecimalRound(&expectedTotal, &tenth, 0, .plain)
        check("S-032 the estimate is this year's income after deductions at the household's rate, minus payments",
              thisTaxable <= 0 || (estimate?.total == expectedTotal && estimate?.balance == expectedTotal - model.taxPayments(taxYear).booked))

        // S-077 The year's tax from the commune's tariffs
        model.setTaxAssessment(nil, for: taxYear - 1)
        check("S-077 without a commune there is no tariff, and the rate by hand is used",
              model.taxBreakdown(taxYear) == nil && { if case .handRate = model.taxEstimate(taxYear)?.source { true } else { thisTaxable <= 0 } }())
        model.settings.letterAddress = "Rheingasse 12\n4058 Basel"
        check("S-077 the commune comes from the address on letters", model.taxCommune?.id == 2701)
        model.settings.letterAddress = ""
        model.settings.taxCommune = 2701
        let basel = model.taxBreakdown(taxYear)
        let byTariff = model.taxEstimate(taxYear)
        check("S-077 the estimate is the sum of federal, canton, commune and church tax",
              basel != nil && byTariff?.source == .tariffs(TaxTariffs.shared.year) && abs((byTariff?.total.double ?? 0) - (basel?.total ?? -9)) <= 0.5)
        if let payer = model.taxAdults(taxYear).first {
            let before = payer.taxChurch
            payer.taxChurch = TaxChurch.roman.rawValue
            check("S-077 a church adds its tax", (model.taxBreakdown(taxYear)?.church ?? 0) > 0 || (basel?.canton ?? 0) == 0)
            payer.taxChurch = before
        }
        if model.taxAdults(taxYear).count > 1 {
            model.settings.taxSeparately = true
            check("S-077 two returns add up to another tax than one", model.taxBreakdown(taxYear) != basel)
            model.settings.taxSeparately = false
        }

        // S-078 Ways to pay less tax
        let savedExtras = model.settings.taxExtras
        model.settings.taxExtras = []
        let plain = model.taxBreakdown(taxYear)?.total ?? 0
        model.setTaxExtra(1_000, .commuting, for: taxYear)
        let withWay = model.taxBreakdown(taxYear)?.total ?? 0
        check("S-078 the way to work lowers the tax, and only in its year", withWay < plain && model.taxExtras(taxYear - 1).isEmpty)
        let shown = model.taxSavings(taxYear).entered[.commuting] ?? 0
        check("S-078 the saving shown is the difference it makes", abs(shown - (plain - withWay)) < 0.5)
        model.setTaxExtra(90_000, .meals, for: taxYear)
        check("S-078 meals count up to their cap", model.taxYearReport(taxYear).facts.meals <= 3_200 * Decimal(max(1, model.taxYearReport(taxYear).facts.salaries.count)))
        model.setTaxExtra(nil, .commuting, for: taxYear)
        model.setTaxExtra(nil, .meals, for: taxYear)
        check("S-078 clearing a field brings the old tax back", model.settings.taxExtras.isEmpty && model.taxBreakdown(taxYear)?.total == plain)
        check("S-078 nothing to pay in is suggested for a year that is over",
              model.taxSavings(taxYear - 1).steps.allSatisfy { if case .payPillar3a = $0.action { false } else { true } })

        // S-088 The general deductions of the tax return
        func taxWith(_ amount: Decimal, _ kind: TaxExtra) -> Double {
            model.settings.taxExtras = []
            model.setTaxExtra(amount, kind, for: taxYear)
            return model.taxBreakdown(taxYear)?.total ?? 0
        }
        check("S-088 each general deduction lowers the tax",
              [TaxExtra.training, .contributions, .parties, .property, .support, .inNeed, .disability].allSatisfy { taxWith(7_000, $0) < plain })
        check("S-088 parties count up to the limit", taxWith(10_600, .parties) == taxWith(50_000, .parties))
        check("S-088 too little support for someone in need doesn't count", taxWith(1_000, .inNeed) == plain)
        _ = taxWith(7_000, .disability)
        let careSaving = model.taxSavings(taxYear).entered[.disability] ?? 0
        check("S-088 the saving shown for care is the difference it makes", abs(careSaving - (plain - (model.taxBreakdown(taxYear)?.total ?? 0))) < 0.5)
        model.settings.taxExtras = ["\(taxYear) support 5000"]
        check("S-088 an amount entered before still counts, as alimony", model.taxExtras(taxYear)[.support] == 5_000)
        model.settings.taxExtras = savedExtras
        model.settings.taxCommune = savedCommune
        model.settings.letterAddress = savedAddress
        model.settings.taxRate = savedRate
        model.settings.taxAssessments = savedAssessments
        model.save()

        // S-033 The financial year month by month, exported
        let yearReport = model.yearReport()
        let csv = model.yearCSV()
        let csvText = String(decoding: csv.dropFirst(3), as: UTF8.self)
        let csvLines = csvText.split(separator: "\r\n")
        check("S-033 CSV has a byte order mark, semicolons and one row per booking",
              Array(csv.prefix(3)) == [0xEF, 0xBB, 0xBF] && csvLines.first?.contains(";") == true
              && csvLines.count == yearReport.occurrences.count + 1)
        check("S-033 CSV amounts are written as 1234.50",
              yearReport.occurrences.isEmpty || csvLines.dropFirst().allSatisfy { $0.range(of: #";-?\d+\.\d{2};"#, options: .regularExpression) != nil })
        let summaryPDF = PDFDocument(data: model.yearPDF(yearReport))
        check("S-033 the PDF summary is one page", summaryPDF?.pageCount == 1)

        // S-034 Household members
        let visitor = Member(name: "Selftest Member")
        visitor.allergies = "Selftest pollen"
        model.context.insert(visitor)
        let visitorEntry = Entry(summary: "Selftest member entry", amount: 10, kind: .expense, date: .today)
        visitorEntry.member = visitor
        model.context.insert(visitorEntry)
        model.save()
        let healthBoard = NSPasteboard(name: NSPasteboard.Name("ch.keystone.native.selftest"))
        model.copyHealthSummary(of: visitor, to: healthBoard)
        check("S-034 Copy puts the health summary on the clipboard",
              healthBoard.string(forType: .string)?.hasPrefix("Selftest Member") == true
              && healthBoard.string(forType: .string)?.contains("Selftest pollen") == true)
        healthBoard.releaseGlobally()
        model.delete(visitor)
        check("S-034 a deleted member's entries become shared", visitorEntry.member == nil && model.fetch(Entry.self).contains { $0 === visitorEntry })
        model.context.delete(visitorEntry)
        model.save()
        model.notice = nil

        // S-035 Medicines
        let patient = Member(name: "Selftest Patient")
        model.context.insert(patient)
        model.save()
        model.newMedicine(for: patient)
        model.medicineForm?.name = "Selftest tablets"
        model.medicineForm?.morning = true
        model.medicineForm?.evening = true
        model.medicineForm?.stockText = "20"
        model.medicineForm?.countedOn = Day.today.date()
        model.medicineForm?.packText = "30"
        let tablets = model.saveMedicineForm()
        check("S-035 runs out on the counted day plus stock over the daily dose", tablets?.supply.runsOutOn == Day.today.adding(days: 9))
        if let tablets { model.refill(tablets) }
        check("S-035 Refilled adds one pack, counted today", tablets?.stock == 50 && tablets?.countedOn == .today)

        // S-036 Work
        model.newJob(for: patient)
        model.jobForm?.employer = "Selftest Spital"
        model.jobForm?.managerName = "Martin Frei"
        model.jobForm?.managerPhone = "061 555 01 01"
        model.jobForm?.certificateFromDay = 3
        model.jobForm?.hasStart = true
        model.jobForm?.startedOn = Day.today.adding(years: -2).date()
        let job = model.saveJobForm()
        check("S-036 a job is saved with its certificate day", job?.certificateFromDay == 3 && job?.member === patient)
        check("S-036 Bern scale line without a sick pay insurer", job.flatMap { model.sickPayLine(for: $0) }?.contains("2 months") == true)

        // S-037 Person view
        model.show(person: patient)
        check("S-037 the person view shows the member's own items and hides shared ones",
              model.inView(patient) && !model.inView(nil) && model.householdMember == patient.persistentModelID)

        model.undoManager?.removeAllActions()
        model.delete(patient)
        check("S-037 deleting the shown member shows everyone again", model.personView == nil)
        check("S-034 deleting a member deletes their medicines", !model.fetch(Medicine.self).contains { $0.name == "Selftest tablets" })
        check("S-036 deleting a member deletes their jobs",
              !model.fetch(Employment.self).contains { $0.employer == "Selftest Spital" })
        model.notice = nil
    }
}
