import Foundation
import PDFKit
import SwiftData
import UniformTypeIdentifiers
import KeystoneKit

/// A bank statement read and waiting to be ticked (S-048).
struct StatementReview: Identifiable, Equatable {
    let id = UUID()
    var fileName: String
    var rows: [StatementRow]
    /// The account the bookings go to; found by the statement's IBAN when it names one of ours.
    var account: PersistentIdentifier?
    var closingBalance: Decimal?

    var ticked: [StatementRow] { rows.filter { $0.isTicked && !$0.isDuplicate } }
    var duplicates: Int { rows.filter(\.isDuplicate).count }
}

extension AppModel {
    /// The files the open panel offers: camt XML, CSV and text exports, PDFs.
    static let statementTypes: [UTType] = [.xml, .commaSeparatedText, .tabSeparatedText, .plainText, .pdf]
        + [UTType(filenameExtension: "camt")].compactMap { $0 }

    /// File ▸ Import Bank Statement… (⇧⌘I).
    func importStatement() {
        closeForms()
        clearSearch()
        pickingStatement = true
    }

    /// Reads a statement and opens the list to tick; a file Keystone can't read says why in the notice.
    func readStatement(_ file: URL) {
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        do {
            let statement = try BankStatements.read(file) { PDFDocument(url: $0)?.string ?? "" }
            let own = accounts
            let earlier = fetch(Entry.self).map { entry in
                EarlierEntry(text: entry.summary, category: entry.category, isIncome: entry.kind == .income, date: entry.date,
                             bankReference: entry.bankReference)
            }
            let rows = StatementImport.rows(statement, earlier: earlier, ownIbans: Set(own.map(\.iban).filter { !$0.isEmpty }))
            let match = statement.iban.flatMap { iban in own.first { $0.iban.filter { !$0.isWhitespace }.uppercased() == iban } }
            statementReview = StatementReview(fileName: file.lastPathComponent, rows: rows,
                                              account: (match ?? own.first)?.persistentModelID,
                                              closingBalance: statement.closingBalance)
            if rows.isEmpty { notice = Notice(text: String(localized: "No bookings found in “\(file.lastPathComponent)”.")) }
        } catch {
            notice = Notice(text: Self.statementProblem(error))
        }
    }

    static func statementProblem(_ error: Error) -> String {
        switch error as? StatementError {
        case .notCamt: String(localized: "This XML file isn’t a camt bank statement.")
        case .noColumns: String(localized: "Couldn’t find the date and amount columns in this file.")
        case .notRevolut:
            String(localized: "Keystone reads PDF statements from Revolut. For other banks, download the statement as camt.053 (XML) or CSV from e-banking.")
        default: String(localized: "Unable to read this file as a bank statement.")
        }
    }

    /// Adds the ticked bookings as one-time entries in the chosen account, with Undo.
    @discardableResult
    func addStatement() -> [Entry] {
        guard let review = statementReview else { return [] }
        let all = accounts
        let account = self.account(review.account) ?? all.first
        var added: [Entry] = []
        for row in review.ticked {
            let line = row.line
            let amount = abs(line.amount)
            let entry: Entry
            if row.isTransfer, let other = all.first(where: { $0.iban.filter { !$0.isWhitespace }.uppercased() == line.counterIban }) {
                // Out of this account into the other, or the other way round.
                let (from, to) = line.amount < 0 ? (account, other) : (other, account)
                entry = Entry(summary: line.text, amount: amount, kind: .transfer, date: line.date, account: from, toAccount: to)
            } else {
                entry = Entry(summary: line.text, category: Categories.stored(row.category), amount: amount, kind: line.amount > 0 ? .income : .expense,
                              date: line.date, account: account)
            }
            entry.bankReference = line.reference
            context.insert(entry)
            added.append(entry)
        }
        statementReview = nil
        save()
        guard !added.isEmpty else { return added }
        let text = Formats.inflected(AttributedString(localized: "Added ^[\(added.count) entry](inflect: true) from the statement"))
        registerUndo(String(localized: "Import Bank Statement"), notice: text) { model in
            for entry in added { model.context.delete(entry) }
            model.save()
        }
        sidebar = .transactions
        return added
    }
}
