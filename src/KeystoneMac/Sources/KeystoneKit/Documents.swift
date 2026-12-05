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
    func freePath(_ planned: String, current: String?) -> String {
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
