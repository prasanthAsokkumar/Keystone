import Foundation

/// The payment part of a Swiss QR-bill, read from its QR code (Swiss Payments Code, SPC 0200) (S-015).
/// The data is exact: no guessing of amounts or account numbers, so it wins over any other reading.
public struct QrBill: Equatable, Sendable, Codable {
    /// The account to pay to, without spaces (an IBAN or a QR-IBAN).
    public var iban: String
    public var creditor: String
    /// Nil when the bill leaves the amount open, like a donation slip.
    public var amount: Decimal?
    public var currency: String
    /// QRR (QR reference), SCOR (creditor reference) or NON.
    public var referenceType: String
    public var reference: String
    public var message: String
    /// From Swico S1 bill information, when the invoicer gives it.
    public var invoiceDate: Day?
    /// The invoice date plus the payment term without discount.
    public var dueDate: Day?

    /// "CH44 3199 9123 0008 8901 2".
    public var formattedIban: String { Self.groups(iban, of: 4) }

    /// A QR reference prints as 2 + 5×5 digits, a creditor reference in groups of 4.
    public var formattedReference: String {
        guard !reference.isEmpty else { return "" }
        if referenceType == "QRR", reference.count == 27 {
            return String(reference.prefix(2)) + " " + Self.groups(String(reference.dropFirst(2)), of: 5)
        }
        return Self.groups(reference, of: 4)
    }

    /// A stored reference in its printed groups: QR references (27 digits) as 2 + 5×5, others in fours.
    public static func formatted(reference: String) -> String {
        QrBill(iban: "", creditor: "", amount: nil, currency: "CHF", referenceType: reference.count == 27 && reference.allSatisfy(\.isNumber) ? "QRR" : "SCOR",
               reference: reference, message: "").formattedReference
    }

    static func groups(_ text: String, of size: Int) -> String {
        stride(from: 0, to: text.count, by: size).map { start in
            let from = text.index(text.startIndex, offsetBy: start)
            return String(text[from..<(text.index(from, offsetBy: size, limitedBy: text.endIndex) ?? text.endIndex)])
        }.joined(separator: " ")
    }

    /// Reads the text of a QR code; nil when it isn't a Swiss QR-bill.
    public static func parse(_ payload: String?) -> QrBill? {
        guard let payload, !payload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let lines = payload.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        func line(_ index: Int) -> String { index < lines.count ? lines[index] : "" }
        guard line(0) == "SPC", line(1).hasPrefix("02") else { return nil }
        let iban = line(3).replacingOccurrences(of: " ", with: "").uppercased()
        guard iban.range(of: #"^(CH|LI)\d{2}[0-9A-Z]{17}$"#, options: .regularExpression) != nil else { return nil }
        let amount = Decimal(string: line(18), locale: Locale(identifier: "en_US_POSIX")).flatMap { $0 > 0 ? $0 : nil }
        let referenceType = ["QRR", "SCOR"].contains(line(27)) ? line(27) : "NON"
        let information = line(30) == "EPD" ? line(31) : ""
        let dates = billInformation(information)
        return QrBill(iban: iban, creditor: line(5), amount: amount, currency: line(19).count == 3 ? line(19) : "CHF",
                      referenceType: referenceType, reference: line(28).replacingOccurrences(of: " ", with: ""),
                      message: line(29), invoiceDate: dates.invoice, dueDate: dates.due)
    }

    /// Swico "S1": /11/ is the invoice date (YYMMDD), /40/ the payment terms ("discount:days;…");
    /// the term without discount gives the due date.
    static func billInformation(_ information: String) -> (invoice: Day?, due: Day?) {
        guard information.hasPrefix("//S1/") else { return (nil, nil) }
        let parts = information.dropFirst(5).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        var invoice: Day?
        var days: Int?
        var index = 0
        while index + 1 < parts.count {
            let (tag, content) = (parts[index], parts[index + 1])
            if tag == "11", content.count >= 6, let y = Int(content.prefix(2)), let m = Int(content.dropFirst(2).prefix(2)),
               let d = Int(content.dropFirst(4).prefix(2)), (1...12).contains(m), (1...31).contains(d) {
                invoice = Day(2000 + y, m, d)
            }
            if tag == "40" {
                for condition in content.split(separator: ";") {
                    let pieces = condition.split(separator: ":")
                    if pieces.count == 2, let discount = Decimal(string: String(pieces[0])), discount == 0, let term = Int(pieces[1]) {
                        days = term
                    }
                }
            }
            index += 2
        }
        return (invoice, invoice.flatMap { start in days.map { start.adding(days: $0) } })
    }
}

/// What Keystone read from a paper: guesses from the file name or the AI, and the QR-bill if there is one.
public struct PaperReading: Equatable, Sendable {
    public var sender = ""
    public var amount: Decimal?
    public var iban = ""
    public var reference = ""
    public var date: Day?
    public var dueDate: Day?

    public init(sender: String = "", amount: Decimal? = nil, iban: String = "", reference: String = "", date: Day? = nil, dueDate: Day? = nil) {
        self.sender = sender
        self.amount = amount
        self.iban = iban
        self.reference = reference
        self.date = date
        self.dueDate = dueDate
    }

    /// The QR-bill wins for amount, payee, IBAN and reference; its dates fill in only what is missing.
    public func with(_ bill: QrBill?) -> PaperReading {
        guard let bill else { return self }
        var merged = self
        if let amount = bill.amount { merged.amount = amount }
        if !bill.creditor.isEmpty { merged.sender = bill.creditor }
        merged.iban = bill.iban
        if !bill.reference.isEmpty { merged.reference = bill.reference }
        merged.date = date ?? bill.invoiceDate
        merged.dueDate = dueDate ?? bill.dueDate
        return merged
    }
}
