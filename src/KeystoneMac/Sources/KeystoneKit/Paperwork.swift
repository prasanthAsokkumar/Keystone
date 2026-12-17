import Foundation
import PDFKit
import Vision

/// How long to keep a paper, following common Swiss practice (S-016). A guide, not legal advice.
public enum RetentionGuide {
    /// The first day it may be thrown away; nil to keep it (payslips, contracts, policies, open bills).
    public static func keepUntil(kind: DocumentKind, date: Day, paidOn: Day?, isOpenBill: Bool) -> Day? {
        switch kind {
        case .bill, .invoice:
            if isOpenBill { return nil }
            return Day((paidOn ?? date).year + 5, 12, 31)
        case .statement, .notice: return Day(date.year + 10, 12, 31)
        case .letter: return Day(date.year + 2, 12, 31)
        case .payslip, .contract, .policy, .other: return nil
        }
    }

    public static func canBeThrownAway(kind: DocumentKind, date: Day, paidOn: Day?, isOpenBill: Bool, today: Day) -> Bool {
        keepUntil(kind: kind, date: date, paidOn: paidOn, isOpenBill: isOpenBill).map { $0 < today } ?? false
    }

    /// Why a kind is kept as long as it is (English; the app translates it).
    public static func reason(_ kind: DocumentKind) -> String {
        switch kind {
        case .bill, .invoice: "Bills and receipts: 5 years after paying"
        case .statement, .notice: "Tax-relevant papers: 10 years"
        case .letter: "Letters: 2 years, unless they matter longer"
        case .payslip: "Salary papers: until retirement, to check your AHV account"
        case .contract, .policy: "Contracts and policies: while they run, and 10 years after"
        case .other: "Keep as long as it matters"
        }
    }
}

/// Which papers belong to Insurance or Taxes, from their type, sender and title (S-016 topics; S-017, S-031 pages).
public enum PaperTopic {
    static let insuranceWords = ["insurance", "versicherung", "krankenkasse", "assurance", "assicurazione", "prämie", "praemie", "police"]
    static let taxWords = ["tax", "steuer", "impôt", "impot", "imposta", "imposte"]
    /// Common Swiss insurers, matched as whole words of the sender (Zurich and CSS are left out: a city, and too short).
    public static let swissInsurers = [
        "Helsana", "Swica", "Sanitas", "Visana", "Concordia", "KPT", "Atupri", "ÖKK", "OKK", "Sympany", "Assura",
        "Groupe Mutuel", "EGK", "Agrisano", "Aquilana", "Sumiswalder", "Mobiliar", "Allianz", "Generali", "Baloise",
        "Bâloise", "Helvetia", "Vaudoise", "Smile", "Wefox", "TCS", "Coop Rechtsschutz", "Protekta", "Orion", "Dextra",
        "Suva", "Swiss Life", "Pax", "Elvia", "Emmental Versicherung", "GVB", "AXA",
    ]

    public static func isInsurance(kind: DocumentKind, title: String, sender: String) -> Bool {
        kind == .policy || mentions(title, sender, insuranceWords) || fromSwissInsurer(sender)
    }

    public static func isTax(title: String, sender: String) -> Bool {
        mentions(title, sender, taxWords)
    }

    public static func fromSwissInsurer(_ sender: String) -> Bool {
        swissInsurers.contains { name in
            sender.range(of: #"(?<!\p{L})"# + NSRegularExpression.escapedPattern(for: name) + #"(?!\p{L})"#,
                         options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    static func mentions(_ title: String, _ sender: String, _ words: [String]) -> Bool {
        words.contains { title.localizedCaseInsensitiveContains($0) || sender.localizedCaseInsensitiveContains($0) }
    }
}

/// Reads the words of a file so search finds them: a PDF's text, or for scans and photos macOS text recognition.
public enum DocumentText {
    /// The file's text, or "" when there is none. Scans take a while, one after the other.
    public static func read(_ file: URL) async -> String { await VisionQueue.run { readNow(file) } }

    private static func readNow(_ file: URL) -> String {
        let ext = file.pathExtension.lowercased()
        if ext == "pdf" {
            guard let pdf = PDFDocument(url: file) else { return "" }
            let text = pdf.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            // A PDF that is only page pictures (a phone scan) has no text: recognise its first pages.
            if text.count >= 20 { return text }
            let pages = (0..<min(pdf.pageCount, 5)).compactMap { index -> CGImage? in
                guard let page = pdf.page(at: index) else { return nil }
                return render(page)
            }
            return pages.map(recognise).joined(separator: "\n")
        }
        if ["txt", "md", "csv"].contains(ext) { return (try? String(contentsOf: file, encoding: .utf8)) ?? "" }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return "" }
        return recognise(image)
    }

    static func render(_ page: PDFPage) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let scale = 2200 / max(bounds.width, bounds.height, 1)
        let width = Int(bounds.width * scale), height = Int(bounds.height * scale)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: context)
        return context.makeImage()
    }

    /// Vision text recognition, German and English first (Swiss papers), then French and Italian.
    static func recognise(_ image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["de-DE", "en-US", "fr-FR", "it-IT"]
        request.usesLanguageCorrection = true
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

/// The documents search: every word typed must appear in the title, sender, notes or the file's text.
public enum DocumentSearch {
    public static func matches(_ query: String, in fields: [String]) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return true }
        return words.allSatisfy { word in
            fields.contains { $0.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }
}
