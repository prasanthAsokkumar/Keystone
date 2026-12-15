import CryptoKit
import Foundation

/// What kind of paper a document is. Stored by its raw value.
public enum DocumentKind: String, Codable, CaseIterable, Sendable {
    case bill, invoice, letter, notice, contract, policy, statement, payslip, other

    /// The English name, used for file and folder names so files stay put when the language changes.
    public var englishName: String {
        switch self {
        case .bill: "Bill"
        case .invoice: "Invoice"
        case .letter: "Letter"
        case .notice: "Notice"
        case .contract: "Contract"
        case .policy: "Policy"
        case .statement: "Statement"
        case .payslip: "Payslip"
        case .other: "Other"
        }
    }

    /// The folder for this kind: "Bills", "Policies", "Other".
    public var folderName: String {
        switch self {
        case .other: "Other"
        case .policy: "Policies"
        default: englishName + "s"
        }
    }

    /// Bills and invoices have an amount to pay.
    public var isPayable: Bool { self == .bill || self == .invoice }
}

/// Files documents in the documents folder as `Person/Year/Type/yyyy-MM-dd Title.ext` (S-011).
/// Plain file work, no database: the app keeps the path it returns.
public struct DocumentFiler: Sendable {
    /// Documents without a member go here.
    public static let householdFolder = "Household"
    /// Deleted files are moved here, never removed.
    public static let deletedFolder = "Deleted"
    public static let defaultFolderName = "Keystone"

    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// `~/Documents/Keystone`, the earlier app's default too.
    public static func defaultRoot(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appending(path: "Documents", directoryHint: .isDirectory).appending(path: defaultFolderName, directoryHint: .isDirectory)
    }

    public func url(_ relativePath: String) -> URL {
        root.appending(path: relativePath)
    }

    public func exists(_ relativePath: String) -> Bool {
        !relativePath.isEmpty && FileManager.default.fileExists(atPath: url(relativePath).path)
    }

    /// Where a document with these details belongs, relative to the root, before any number is added.
    public static func plannedPath(kind: DocumentKind, title: String, date: Day, person: String?, fileExtension: String) -> String {
        let folder = safeName(person?.trimmingCharacters(in: .whitespaces).isEmpty == false ? person! : householdFolder)
        var name = safeName(title.trimmingCharacters(in: .whitespaces).isEmpty ? kind.englishName : title)
        if name.count > 80 { name = String(name.prefix(80)).trimmingCharacters(in: .whitespaces) }
        let ext = fileExtension.isEmpty ? "" : "." + fileExtension.lowercased()
        return [folder, String(date.year), kind.folderName, "\(date.iso) \(name)\(ext)"].joined(separator: "/")
    }

    /// Copies a new file in. Returns its path relative to the root.
    public func add(_ source: URL, kind: DocumentKind, title: String, date: Day, person: String?) throws -> String {
        let target = freePath(Self.plannedPath(kind: kind, title: title, date: date, person: person,
                                               fileExtension: source.pathExtension), current: nil)
        let full = url(target)
        try FileManager.default.createDirectory(at: full.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source, to: full)
        return target
    }

    /// Moves the file when its details now say it belongs elsewhere. Returns the path it ends up at.
    public func refile(_ current: String, kind: DocumentKind, title: String, date: Day, person: String?) throws -> String {
        let planned = Self.plannedPath(kind: kind, title: title, date: date, person: person,
                                       fileExtension: (current as NSString).pathExtension)
        guard !Self.samePlace(planned, current), exists(current) else { return current }
        let target = freePath(planned, current: current)
        let full = url(target)
        try FileManager.default.createDirectory(at: full.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: url(current), to: full)
        removeEmptyFolders(from: url(current).deletingLastPathComponent())
        return target
    }

    /// Moves the file into `Deleted/`. Returns where it went, so Undo can bring it back.
    @discardableResult
    public func delete(_ relativePath: String) throws -> String? {
        guard exists(relativePath) else { return nil }
        let target = freePath("\(Self.deletedFolder)/\(url(relativePath).lastPathComponent)", current: nil)
        try FileManager.default.createDirectory(at: url(Self.deletedFolder), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: url(relativePath), to: url(target))
        removeEmptyFolders(from: url(relativePath).deletingLastPathComponent())
        return target
    }

    /// Moves a file back from `Deleted/` to where it was (Undo).
    public func restore(_ deletedPath: String, to relativePath: String) throws -> String {
        let target = freePath(relativePath, current: nil)
        try FileManager.default.createDirectory(at: url(target).deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: url(deletedPath), to: url(target))
        return target
    }

    /// Characters macOS, Windows or OneDrive refuse in names become "-"; runs of spaces become one.
    public static func safeName(_ name: String) -> String {
        let invalid = Set("/\\:*?\"<>|")
        let replaced = String(name.map { invalid.contains($0) || $0.isNewline || ($0.asciiValue.map { $0 < 32 } ?? false) ? "-" : $0 })
        let cleaned = replaced.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return cleaned.isEmpty ? "Untitled" : cleaned
    }

    /// The planned path, or "name (2).pdf" and so on when a file already has it.
    public func freePath(_ planned: String, current: String?) -> String {
        let directory = (planned as NSString).deletingLastPathComponent
        let ext = (planned as NSString).pathExtension
        let name = ((planned as NSString).lastPathComponent as NSString).deletingPathExtension
        var candidate = planned
        var number = 2
        while FileManager.default.fileExists(atPath: url(candidate).path),
              candidate.caseInsensitiveCompare(current ?? "") != .orderedSame {
            let file = ext.isEmpty ? "\(name) (\(number))" : "\(name) (\(number)).\(ext)"
            candidate = directory.isEmpty ? file : "\(directory)/\(file)"
            number += 1
        }
        return candidate
    }

    /// A file already numbered "(2)" in the right folder doesn't need to move.
    static func samePlace(_ planned: String, _ current: String) -> Bool {
        if planned.caseInsensitiveCompare(current) == .orderedSame { return true }
        let unnumbered = current.replacingOccurrences(of: #" \(\d+\)(?=\.[^./]*$|$)"#, with: "", options: .regularExpression)
        return planned.caseInsensitiveCompare(unnumbered) == .orderedSame
    }

    private func removeEmptyFolders(from folder: URL) {
        let rootPath = root.standardizedFileURL.path
        var current = folder.standardizedFileURL
        while current.path.hasPrefix(rootPath + "/"),
              let items = try? FileManager.default.contentsOfDirectory(atPath: current.path),
              items.allSatisfy({ $0 == ".DS_Store" }) {
            try? FileManager.default.removeItem(at: current)
            current = current.deletingLastPathComponent()
        }
    }

    /// SHA-256 of a file, to notice the same file filed twice (S-014).
    public static func hash(of file: URL) -> String? {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// Splits a bill too big to pay at once into parts, e.g. a tax bill over six months (S-013).
/// Parts are whole 5 centimes (the smallest Swiss coin); the last takes what is left, so they add up exactly.
public enum InstalmentPlan {
    public static let maxParts = 36

    public struct Part: Equatable, Sendable {
        public var dueDate: Day
        public var amount: Decimal
        public init(dueDate: Day, amount: Decimal) {
            self.dueDate = dueDate
            self.amount = amount
        }
    }

    public static func split(total: Decimal, count: Int, first: Day, everyMonths: Int = 1) -> [Part] {
        let count = min(max(count, 1), maxParts)
        var twentieths = total / Decimal(count) * 20, each = Decimal()
        NSDecimalRound(&each, &twentieths, 0, .down)
        each /= 20
        return (0..<count).map { index in
            Part(dueDate: dueDate(first: first, index: index, everyMonths: everyMonths),
                 amount: index == count - 1 ? total - each * Decimal(count - 1) : each)
        }
    }

    /// Counted from the first part each time, so a plan from 31 January is due on 28 February and 31 March.
    public static func dueDate(first: Day, index: Int, everyMonths: Int) -> Day {
        first.adding(months: index * min(max(everyMonths, 1), 12))
    }

    /// Where a bill paid in parts stands: the next part, what's left, and whether all are paid.
    public struct Progress: Equatable, Sendable {
        public let nextIndex: Int?
        public let nextDueDate: Day?
        public let nextAmount: Decimal
        public let amountLeft: Decimal
        public var isPaid: Bool { nextIndex == nil }
    }

    /// `parts` in any order; a part with `paidOn` set is paid.
    public static func progress(_ parts: [(dueDate: Day, amount: Decimal, paidOn: Day?)]) -> Progress {
        let ordered = parts.enumerated().sorted { ($0.element.dueDate, $0.offset) < ($1.element.dueDate, $1.offset) }.map(\.element)
        let next = ordered.firstIndex { $0.paidOn == nil }
        let left = ordered.filter { $0.paidOn == nil }.reduce(Decimal(0)) { $0 + $1.amount }
        return Progress(nextIndex: next, nextDueDate: next.map { ordered[$0].dueDate },
                        nextAmount: next.map { ordered[$0].amount } ?? 0, amountLeft: left)
    }
}

/// What Keystone knows about a paper when comparing it with those already filed.
public struct PaperFacts: Sendable, Equatable {
    public var hash: String
    public var reference: String
    public var sender: String
    public var amount: Decimal?
    public var date: Day?

    public init(hash: String = "", reference: String = "", sender: String = "", amount: Decimal? = nil, date: Day? = nil) {
        self.hash = hash
        self.reference = reference
        self.sender = sender
        self.amount = amount
        self.date = date
    }
}

/// Notices a document being filed a second time, so bills aren't counted or reminded twice (S-014).
public enum DuplicateFinder {
    public enum Match: Sendable, Equatable {
        /// Byte for byte the same file.
        case sameFile
        /// The same QR-bill reference: the same bill, perhaps scanned again.
        case sameBill
        /// Same sender, amount and date: very likely the same paper.
        case similar
    }

    /// The index of the filed paper this one repeats, the surest match first; nil when it is new.
    public static func find(_ paper: PaperFacts, in filed: [PaperFacts]) -> (index: Int, match: Match)? {
        if !paper.hash.isEmpty, let index = filed.firstIndex(where: { $0.hash == paper.hash }) {
            return (index, .sameFile)
        }
        let reference = clean(paper.reference)
        if reference.count >= 6, let index = filed.firstIndex(where: { clean($0.reference) == reference }) {
            return (index, .sameBill)
        }
        if let amount = paper.amount, amount > 0, let date = paper.date,
           let index = filed.firstIndex(where: { $0.amount == amount && $0.date == date && sameSender($0.sender, paper.sender) }) {
            return (index, .similar)
        }
        return nil
    }

    /// "Helsana" and "Helsana Versicherungen AG" are the same sender.
    public static func sameSender(_ a: String, _ b: String) -> Bool {
        let a = a.trimmingCharacters(in: .whitespaces), b = b.trimmingCharacters(in: .whitespaces)
        guard !a.isEmpty, !b.isEmpty else { return false }
        return a.localizedCaseInsensitiveContains(b) || b.localizedCaseInsensitiveContains(a)
    }

    static func clean(_ reference: String) -> String { String(reference.filter { $0.isLetter || $0.isNumber }) }
}

/// First guesses for a file added without the AI: its type from words in the name, its date from a date in the name.
public enum PaperGuess {
    public static func kind(fromName name: String) -> DocumentKind {
        let words = name.lowercased()
        let rules: [(DocumentKind, [String])] = [
            (.payslip, ["lohn", "payslip", "salär", "salaire", "gehalt"]),
            (.policy, ["police", "policy", "versicherungsausweis"]),
            (.invoice, ["invoice", "faktura"]),
            (.bill, ["rechnung", "bill", "facture", "qr"]),
            (.statement, ["auszug", "statement", "kontoauszug", "relevé"]),
            (.contract, ["vertrag", "contract", "contrat"]),
            (.notice, ["verfügung", "veranlagung", "notice", "mahnung", "bescheid"]),
            (.letter, ["brief", "letter", "schreiben"]),
        ]
        return rules.first { _, keys in keys.contains { words.contains($0) } }?.0 ?? .other
    }

    /// "2026-03-04 Dentist.pdf", "20260304_scan.pdf" or "04.03.2026 Rechnung.pdf" give 4 March 2026.
    public static func date(fromName name: String) -> Day? {
        let patterns = [#"(20\d\d)-(\d\d)-(\d\d)"#, #"(20\d\d)(\d\d)(\d\d)"#, #"(\d\d)\.(\d\d)\.(20\d\d)"#]
        for (index, pattern) in patterns.enumerated() {
            guard let match = name.range(of: pattern, options: .regularExpression) else { continue }
            let digits = name[match].split { !$0.isNumber }.map(String.init)
            let parts = digits.count == 3 ? digits : [String(digits[0].prefix(4)), String(digits[0].dropFirst(4).prefix(2)), String(digits[0].suffix(2))]
            let (y, m, d) = index == 2 ? (Int(parts[2]), Int(parts[1]), Int(parts[0])) : (Int(parts[0]), Int(parts[1]), Int(parts[2]))
            if let y, let m, let d, (1...12).contains(m), (1...31).contains(d) { return Day(y, m, d) }
        }
        return nil
    }

    /// The name without its date and without filler words like "scan".
    public static func title(fromName name: String) -> String {
        var title = name
        for pattern in [#"20\d\d-\d\d-\d\d"#, #"20\d\d\d\d\d\d"#, #"\d\d\.\d\d\.20\d\d"#] {
            title = title.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        title = title.replacingOccurrences(of: "_", with: " ")
        title = title.split(separator: " ").filter { !["scan", "img", "image"].contains($0.lowercased()) }.joined(separator: " ")
        return title.trimmingCharacters(in: CharacterSet(charactersIn: " -.")).isEmpty ? "" : title.trimmingCharacters(in: CharacterSet(charactersIn: " -."))
    }
}

/// What switching the documents folder means for papers already filed (S-057). Keystone never moves files when the
/// folder changes: paths are kept relative, so a folder the user moved themselves (into OneDrive, say) keeps working,
/// and papers whose files aren't in the new folder are counted, so the switch can be confirmed instead of silent.
public struct DocumentsFolderChange: Equatable, Sendable {
    /// Filed papers with a file.
    public let filed: Int
    /// Of those, the ones the new folder doesn't have.
    public let missing: Int

    public var losesFiles: Bool { missing > 0 }

    /// Compares the filed papers' relative paths against the new folder. Papers filed without a file don't count.
    public static func check(paths: [String], newRoot: URL) -> DocumentsFolderChange {
        let filer = DocumentFiler(root: newRoot)
        let withFile = paths.filter { !$0.isEmpty }
        return DocumentsFolderChange(filed: withFile.count, missing: withFile.filter { !filer.exists($0) }.count)
    }
}
