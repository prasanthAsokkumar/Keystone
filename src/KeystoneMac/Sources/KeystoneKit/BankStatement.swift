// Read on the Mac only: iOS has no XMLDocument, and the phone doesn't import statements.
#if os(macOS)
import Foundation

/// One booking on a bank statement (S-048). `amount` is negative for money going out.
public struct BankLine: Equatable, Sendable {
    public var date: Day
    public var amount: Decimal
    public var text: String
    /// The bank's reference, so the same booking is never imported twice.
    public var reference: String
    /// The other side's account, when the bank gives it; recognises transfers between own accounts.
    public var counterIban: String?

    public init(date: Day, amount: Decimal, text: String, reference: String, counterIban: String? = nil) {
        self.date = date
        self.amount = amount
        self.text = text
        self.reference = reference
        self.counterIban = counterIban
    }
}

/// A statement: its account, its bookings and, when given, the balance at its end.
public struct BankStatement: Equatable, Sendable {
    public var iban: String?
    public var closingBalance: Decimal?
    public var lines: [BankLine]

    public init(iban: String? = nil, closingBalance: Decimal? = nil, lines: [BankLine]) {
        self.iban = iban
        self.closingBalance = closingBalance
        self.lines = lines
    }
}

public enum StatementError: Error, Equatable {
    case notCamt, noColumns, notRevolut, unknownFile
}

/// Reads statements as Swiss banks export them: ISO 20022 camt.053/054/052, CSV with German, French or English
/// column names, and Revolut's PDF (its CHF part).
public enum BankStatements {
    public static let extensions = ["xml", "camt", "csv", "txt", "tsv", "pdf"]

    /// Reads a file by its extension. `pdfText` reads a PDF's text (PDFKit in the app).
    public static func read(_ file: URL, pdfText: (URL) -> String) throws -> BankStatement {
        switch file.pathExtension.lowercased() {
        case "xml", "camt": return try camt(Data(contentsOf: file))
        case "pdf": return try revolut(pdfText(file))
        case "csv", "txt", "tsv": return try csv(lines(of: Data(contentsOf: file)))
        default: throw StatementError.unknownFile
        }
    }

    // MARK: camt

    public static func camt(_ data: Data) throws -> BankStatement {
        guard let document = try? XMLDocument(data: data), let root = document.rootElement() else { throw StatementError.notCamt }
        // camt.053: Stmt, camt.054: Ntfctn, camt.052: Rpt. Namespaces differ by version, so names are matched locally.
        let reports = descendants(root).filter { ["Stmt", "Ntfctn", "Rpt"].contains($0.localName ?? "") }
        guard !reports.isEmpty else { throw StatementError.notCamt }
        var iban: String?
        var closing: Decimal?
        var lines: [BankLine] = []
        for report in reports {
            iban = iban ?? path(report, "Acct", "Id", "IBAN")?.stringValue
            for balance in children(report, "Bal") where path(balance, "Tp", "CdOrPrtry", "Cd")?.stringValue == "CLBD" {
                closing = amount(balance) ?? closing
            }
            for entry in children(report, "Ntry") {
                let status = path(entry, "Sts", "Cd")?.stringValue ?? path(entry, "Sts")?.stringValue
                if status == "PDNG" || status == "INFO" { continue }   // not booked yet
                guard let entryAmount = amount(entry),
                      let date = readDate(path(entry, "BookgDt")) ?? readDate(path(entry, "ValDt")) else { continue }
                let entryRef = path(entry, "AcctSvcrRef")?.stringValue ?? path(entry, "NtryRef")?.stringValue ?? ""
                let entryText = path(entry, "AddtlNtryInf")?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let details = descendants(entry).filter { $0.localName == "TxDtls" }
                // A collective booking lists each payment with its own amount; those become separate lines.
                if details.count > 1, details.allSatisfy({ txAmount($0, entryAmount) != nil }) {
                    for (i, detail) in details.enumerated() {
                        let value = txAmount(detail, entryAmount)!
                        lines.append(BankLine(date: date, amount: value, text: describe(detail, entryText, value),
                                              reference: reference(detail, "\(entryRef)#\(i + 1)"), counterIban: counterIban(detail, value)))
                    }
                } else if let detail = details.first {
                    lines.append(BankLine(date: date, amount: entryAmount, text: describe(detail, entryText, entryAmount),
                                          reference: reference(detail, entryRef), counterIban: counterIban(detail, entryAmount)))
                } else {
                    lines.append(BankLine(date: date, amount: entryAmount, text: clean(entryText), reference: entryRef))
                }
            }
        }
        return BankStatement(iban: normalize(iban), closingBalance: closing, lines: lines)
    }

    private static func children(_ element: XMLElement?, _ name: String) -> [XMLElement] {
        (element?.children ?? []).compactMap { $0 as? XMLElement }.filter { $0.localName == name }
    }

    private static func descendants(_ element: XMLElement) -> [XMLElement] {
        children(element).flatMap { [$0] + descendants($0) }
    }

    private static func children(_ element: XMLElement) -> [XMLElement] {
        (element.children ?? []).compactMap { $0 as? XMLElement }
    }

    /// The first element down a path of local names.
    private static func path(_ start: XMLElement?, _ names: String...) -> XMLElement? {
        var current = start
        for name in names { current = children(current, name).first }
        return current
    }

    /// Debits are negative.
    private static func amount(_ element: XMLElement) -> Decimal? {
        guard let text = path(element, "Amt")?.stringValue, let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
        else { return nil }
        return path(element, "CdtDbtInd")?.stringValue == "DBIT" ? -value : value
    }

    private static func txAmount(_ detail: XMLElement, _ entryAmount: Decimal) -> Decimal? {
        guard let text = (path(detail, "AmtDtls", "TxAmt", "Amt") ?? path(detail, "Amt"))?.stringValue,
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        let indicator = path(detail, "CdtDbtInd")?.stringValue
        return (indicator == nil ? entryAmount < 0 : indicator == "DBIT") ? -value : value
    }

    /// "Counterparty: payment reason", whichever parts the bank gives.
    private static func describe(_ detail: XMLElement, _ entryText: String, _ amount: Decimal) -> String {
        // Paying out: the creditor is the other side; receiving: the debtor.
        let party = amount < 0 ? "Cdtr" : "Dbtr"
        let parties = path(detail, "RltdPties")
        let name = (path(parties, party, "Nm") ?? path(parties, party, "Pty", "Nm"))?.stringValue?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var reason = descendants(detail).filter { $0.localName == "Ustrd" }
            .compactMap { $0.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }.joined(separator: " ")
        if reason.isEmpty { reason = path(detail, "AddtlTxInf")?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
        let text = !name.isEmpty && !reason.isEmpty ? "\(name): \(reason)" : !name.isEmpty ? name : !reason.isEmpty ? reason : entryText
        return clean(text.isEmpty ? entryText : text)
    }

    private static func reference(_ detail: XMLElement, _ fallback: String) -> String {
        let refs = path(detail, "Refs")
        return ["AcctSvcrRef", "TxId", "EndToEndId", "InstrId"].lazy
            .compactMap { children(refs, $0).first?.stringValue }
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty && $0 != "NOTPROVIDED" } ?? fallback
    }

    private static func counterIban(_ detail: XMLElement, _ amount: Decimal) -> String? {
        normalize(path(path(detail, "RltdPties"), amount < 0 ? "CdtrAcct" : "DbtrAcct", "Id", "IBAN")?.stringValue)
    }

    private static func readDate(_ holder: XMLElement?) -> Day? {
        guard let text = (path(holder, "Dt") ?? path(holder, "DtTm"))?.stringValue ?? holder?.stringValue else { return nil }
        return Day(iso: String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(10)))
    }

    // MARK: CSV

    struct CsvLayout {
        var headerRow: Int, separator: Character
        var date: Int, amount: Int?, debit: Int?, credit: Int?
        var text: [Int], balance: Int?, reference: Int?
    }

    static let dateNames = ["buchungsdatum", "booking date", "date de comptabilisation", "transaction date", "abschlussdatum",
                            "datum", "date", "valuta", "value date", "valeur"]
    static let amountNames = ["betrag", "amount", "montant", "umsatz"]
    static let debitNames = ["belastung", "lastschrift", "debit", "débit", "soll", "ausgang"]
    static let creditNames = ["gutschrift", "credit", "crédit", "haben", "eingang"]
    static let textNames = ["buchungstext", "beschreibung", "description", "details", "text", "avisierungstext", "mitteilung",
                            "zahlungsgrund", "verwendungszweck", "empfänger", "auftraggeber", "payee", "libellé", "libelle", "merchant"]
    static let balanceNames = ["saldo", "balance", "solde", "kontostand"]
    static let referenceNames = ["referenz", "reference", "référence", "transaction id", "transaktions-nr", "id"]

    /// UTF-8, else Windows-1252 (Swiss bank exports are one or the other); a BOM is dropped.
    public static func lines(of data: Data) -> [String] {
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? ""
        return text.replacingOccurrences(of: "\u{FEFF}", with: "").components(separatedBy: "\n")
            .map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
    }

    public static func csv(_ lines: [String]) throws -> BankStatement {
        guard let layout = csvLayout(lines) else { throw StatementError.noColumns }
        var bookings: [(line: BankLine, balance: Decimal?)] = []
        for row in lines.indices where row > layout.headerRow {
            let cells = splitCsv(lines[row], layout.separator)
            func cell(_ i: Int?) -> String { i.flatMap { $0 < cells.count ? cells[$0].trimmingCharacters(in: .whitespaces) : nil } ?? "" }
            guard let date = parseDate(cell(layout.date)) else { continue }
            let value: Decimal
            if let column = layout.amount {
                guard let amount = parseAmount(cell(column)) else { continue }
                value = amount
            } else {
                value = abs(parseAmount(cell(layout.credit)) ?? 0) - abs(parseAmount(cell(layout.debit)) ?? 0)
            }
            if value == 0 { continue }   // summary or empty lines
            var seen = Set<String>()
            let text = clean(layout.text.map(cell).filter { !$0.isEmpty && seen.insert($0).inserted }.joined(separator: " "))
            let given = cell(layout.reference)
            let reference = given.isEmpty ? "\(date.iso)|\(value)|\(text)" : given
            bookings.append((BankLine(date: date, amount: value, text: text, reference: reference), parseAmount(cell(layout.balance))))
        }
        // The latest booking's balance is the balance at the end of the statement.
        let newestFirst = bookings.count > 1 && bookings[0].line.date >= bookings[bookings.count - 1].line.date
        let ordered = newestFirst ? bookings : bookings.reversed()
        let last = ordered.max { a, b in a.line.date < b.line.date }.flatMap { newest in
            ordered.first { $0.line.date == newest.line.date && $0.balance != nil }
        }
        let iban = lines.prefix(layout.headerRow + 1).lazy.compactMap { line in
            line.replacingOccurrences(of: " ", with: "").firstMatch(of: /(CH|LI)\d{2}[0-9A-Z]{12,17}/).map { String($0.output.0) }
        }.first
        return BankStatement(iban: normalize(iban), closingBalance: last?.balance, lines: bookings.map(\.line))
    }

    static func csvLayout(_ lines: [String]) -> CsvLayout? {
        for row in lines.indices.prefix(40) {
            let separator = [";", ",", "\t"].max { a, b in
                lines[row].filter { String($0) == a }.count < lines[row].filter { String($0) == b }.count
            }.map(Character.init)!
            let headers = splitCsv(lines[row], separator).map {
                $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"")).lowercased()
            }
            guard headers.count >= 2 else { continue }
            func find(_ names: [String]) -> Int? {
                names.lazy.compactMap { name in headers.firstIndex { $0 == name || $0.contains(name) } }.first
            }
            guard let date = find(dateNames) else { continue }
            let amount = find(amountNames), debit = find(debitNames), credit = find(creditNames)
            guard amount != nil || (debit != nil && credit != nil) else { continue }
            let used = Set([date, amount, debit, credit].compactMap { $0 })
            let text = headers.indices.filter { i in !used.contains(i) && textNames.contains { headers[i].contains($0) } }
            return CsvLayout(headerRow: row, separator: separator, date: date, amount: amount, debit: debit, credit: credit,
                             text: text, balance: find(balanceNames), reference: headers.firstIndex { referenceNames.contains($0) })
        }
        return nil
    }

    /// One CSV line, keeping separators inside quotes.
    static func splitCsv(_ line: String, _ separator: Character) -> [String] {
        var cells: [String] = [], cell = "", quoted = false
        var chars = Array(line)[...]
        while let c = chars.popFirst() {
            if c == "\"" {
                if quoted, chars.first == "\"" { cell.append("\""); chars = chars.dropFirst() } else { quoted.toggle() }
            } else if c == separator && !quoted {
                cells.append(cell)
                cell = ""
            } else {
                cell.append(c)
            }
        }
        cells.append(cell)
        return cells
    }

    static func parseDate(_ text: String) -> Day? {
        let text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        if let match = text.firstMatch(of: /^(\d{4})-(\d{2})-(\d{2})/) {
            return Day(Int(match.1)!, Int(match.2)!, Int(match.3)!)
        }
        if let match = text.firstMatch(of: /^(\d{1,2})[.\/-](\d{1,2})[.\/-](\d{2}|\d{4})\b/) {
            var year = Int(match.3)!
            if year < 100 { year += 2000 }
            let month = Int(match.2)!, day = Int(match.1)!
            guard (1...12).contains(month), (1...31).contains(day) else { return nil }
            return Day(year, month, day)
        }
        return nil
    }

    /// Reads "1'234.50", "-1234.50", "1.234,50", "CHF 12.00" and "(12.00)".
    static func parseAmount(_ raw: String) -> Decimal? {
        var text = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        for junk in ["CHF", "'", "’", " ", "\u{00A0}"] { text = text.replacingOccurrences(of: junk, with: "") }
        guard !text.isEmpty, text != "-" else { return nil }
        let negative = text.hasPrefix("(") && text.hasSuffix(")")
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "()"))
        let comma = text.lastIndex(of: ","), dot = text.lastIndex(of: ".")
        if let comma, dot == nil || comma > dot! {
            text = text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")   // 1.234,50
        } else {
            text = text.replacingOccurrences(of: ",", with: "")   // 1,234.50
        }
        guard text.allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" || $0 == "+" }),
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        return negative ? -value : value
    }

    // MARK: Revolut PDF

    /// Revolut's statement: says so, and lists account transactions.
    public static func isRevolut(_ text: String) -> Bool {
        text.contains("Revolut") && text.contains("Account transactions from")
    }

    /// Each booking is one line, "Nov 1, 2026 Migros 79.40 CHF 210.05 CHF": date, text, amount, balance after it.
    /// Whether money went out or came in follows from the balance, so nothing is guessed. Only the CHF part is read.
    public static func revolut(_ text: String) throws -> BankStatement {
        guard isRevolut(text) else { throw StatementError.notRevolut }
        let rows = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var currency: String?
        var iban: String?
        var closing: Decimal?
        var balance: Decimal?
        var lines: [BankLine] = []
        var noteable = false
        let booking = /^((?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) \d{1,2}, \d{4}) (.+?) (-?[\d,]+\.\d{2}) CHF (-?[\d,]+\.\d{2}) CHF$/
        for (i, row) in rows.enumerated() {
            if let header = row.wholeMatch(of: /([A-Z]{3}) Statement/) {
                currency = String(header.1)
                continue
            }
            guard currency == "CHF" else { continue }
            if iban == nil, row.wholeMatch(of: /[A-Z]{2}\d{2}[A-Z0-9]{10,30}/) != nil { iban = row }
            // The balance summary: opening balance, money out, money in, closing balance.
            if balance == nil, row.hasPrefix("Where your transactions are remitted"), i + 1 < rows.count {
                let figures = rows[i + 1].matches(of: /(-?[\d,]+\.\d{2}) CHF/).compactMap { revolutAmount(String($0.1)) }
                if figures.count == 4 {
                    balance = figures[0]
                    closing = figures[3]
                    continue
                }
            }
            if let match = row.wholeMatch(of: booking), let date = revolutDate(String(match.1)),
               let value = revolutAmount(String(match.3)), let after = revolutAmount(String(match.4)) {
                let description = String(match.2).trimmingCharacters(in: .whitespaces)
                let signed: Decimal = if let before = balance {
                    before + value == after ? value : before - value == after ? -value : guess(description, value)
                } else {
                    guess(description, value)
                }
                balance = after
                // Revolut gives no booking number; date, amount and the balance after it identify a booking.
                lines.append(BankLine(date: date, amount: signed, text: description, reference: "revolut-\(date.iso)-\(signed)-\(after)"))
                noteable = true
                continue
            }
            // A plain note under a booking, like "Purchase of ETH", makes its text clearer.
            if noteable, isNote(row) {
                lines[lines.count - 1].text += " · \(row)"
            } else {
                noteable = false
            }
        }
        return BankStatement(iban: iban, closingBalance: closing, lines: lines)
    }

    /// Lines under a booking that aren't details: no "To:", "Card:", fees or foreign amounts.
    private static func isNote(_ line: String) -> Bool {
        !line.contains(":") && !(line.first?.isNumber ?? true) && !line.hasPrefix("Date Description") && !line.hasPrefix("---")
            && !line.hasPrefix("Page ") && line != "IBAN" && line != "BIC" && !line.contains("Revolut Bank") && line.count < 60
    }

    /// Only when the balance doesn't tell: top-ups and money received come in, the rest goes out.
    private static func guess(_ description: String, _ amount: Decimal) -> Decimal {
        description.localizedCaseInsensitiveContains("top-up") || description.hasPrefix("From ")
            || description.lowercased().hasPrefix("refund") ? amount : -amount
    }

    private static func revolutAmount(_ text: String) -> Decimal? {
        Decimal(string: text.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func revolutDate(_ text: String) -> Day? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        for format in ["MMM d, yyyy", "MMMM d, yyyy"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(identifier: "UTC")!
                return Day(date, calendar: calendar)
            }
        }
        return nil
    }

    // MARK: Shared

    static func normalize(_ iban: String?) -> String? {
        guard let iban, !iban.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return iban.filter { !$0.isWhitespace }.uppercased()
    }

    static func clean(_ text: String) -> String {
        let single = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(single.prefix(200))
    }
}
#endif
