import Foundation

/// Brings Keystone's files along when the documents folder changes (S-069): the filed papers and what is in Inbox,
/// Deleted and Backups. Anything else in the folder isn't Keystone's and stays.
///
/// Nothing is removed until every file is in the new folder and compared: copy all, switch, then (for a move) remove the
/// old ones. A copy that fails takes back what it made, so the old folder is always complete.
public struct FolderTransfer: Sendable {
    public let from: URL
    public let to: URL
    /// Where each file went, by its old path; both relative.
    public private(set) var moved: [String: String] = [:]
    /// New paths this transfer made, as opposed to files that were there already.
    private var created: Set<String> = []

    static let ownFolders = [Inbox.folderName, DocumentFiler.deletedFolder, "Backups"]

    public enum Failure: Error, Equatable {
        case noRoom, notWritable, insideOwnFolder
        /// This file couldn't be copied.
        case file(String)
    }

    public init(from: URL, to: URL) {
        self.from = from
        self.to = to
    }

    /// Both are the same folder, however they are written.
    public var isSameFolder: Bool {
        let a = from.resolvingSymlinksInPath(), b = to.resolvingSymlinksInPath()
        if a.standardizedFileURL.path == b.standardizedFileURL.path { return true }
        let key = URLResourceKey.fileResourceIdentifierKey
        guard let x = try? a.resourceValues(forKeys: [key]).fileResourceIdentifier,
              let y = try? b.resourceValues(forKeys: [key]).fileResourceIdentifier else { return false }
        return x.isEqual(y)
    }

    /// Keystone's files in the old folder: the filed papers that exist, then the contents of its own folders.
    public func files(filed: [String]) -> (papers: [String], others: [String]) {
        let filer = DocumentFiler(root: from)
        var seen: Set<String> = []
        let papers = filed.filter { !$0.split(separator: "/").contains("..") && filer.exists($0) && seen.insert($0).inserted }
        var others: [String] = []
        for folder in Self.ownFolders {
            let base = from.appending(path: folder, directoryHint: .isDirectory)
            guard let walker = FileManager.default.enumerator(atPath: base.path) else { continue }
            for case let name as String in walker {
                let path = "\(folder)/\(name)"
                if name.split(separator: "/").contains(where: { $0.hasPrefix(".") }) { continue }
                guard walker.fileAttributes?[.type] as? FileAttributeType == .typeRegular else { continue }
                if seen.insert(path).inserted { others.append(path) }
            }
        }
        return (papers, others.sorted())
    }

    /// Finds out before the first copy whether it can work.
    public func check(_ files: [String]) throws {
        let target = to.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        let source = from.resolvingSymlinksInPath().standardizedFileURL.path
        // Into its own Inbox, the copies would be scans to file again.
        if Self.ownFolders.contains(where: { target.lowercased().hasPrefix("\(source)/\($0)/".lowercased()) }) { throw Failure.insideOwnFolder }
        do { try FileManager.default.createDirectory(at: to, withIntermediateDirectories: true) } catch { throw Failure.notWritable }
        guard FileManager.default.isWritableFile(atPath: to.path) else { throw Failure.notWritable }
        let size = files.reduce(Int64(0)) { sum, path in
            sum + Int64((try? from.appending(path: path).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        let room = (try? to.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? nil
        // Some network volumes report 0; the copy itself says if they are full.
        if let room, room > 0, room < size + 20_000_000 { throw Failure.noRoom }
    }

    /// Copies one file and compares it. A file that is there already counts as copied; a different one with the same name
    /// is kept, and this one gets a number.
    public mutating func copy(_ path: String) throws {
        guard moved[path] == nil else { return }
        let manager = FileManager.default
        let source = from.appending(path: path), filer = DocumentFiler(root: to)
        if filer.exists(path), manager.contentsEqual(atPath: source.path, andPath: filer.url(path).path) {
            moved[path] = path
            return
        }
        let target = filer.freePath(path, current: nil)
        let full = filer.url(target), folder = full.deletingLastPathComponent()
        // Under a hidden name until it is whole, so nobody takes a half copy for a paper.
        let part = folder.appending(path: ".keystone-\(UUID().uuidString)")
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try manager.copyItem(at: source, to: part)
            guard manager.contentsEqual(atPath: source.path, andPath: part.path) else { throw Failure.file(path) }
            try manager.moveItem(at: part, to: full)
        } catch {
            try? manager.removeItem(at: part)
            throw Failure.file(path)
        }
        moved[path] = target
        created.insert(target)
    }

    /// Takes back the copies of files that have since left the old folder, so no paper is there twice.
    public mutating func forget(allBut current: [String]) {
        let current = Set(current)
        for (path, target) in moved where !current.contains(path) {
            if created.remove(target) != nil { remove(target, in: to) }
            moved[path] = nil
        }
    }

    /// Stopped or failed: the new folder is as it was.
    public mutating func takeBack() {
        for target in created { remove(target, in: to) }
        created = []
        moved = [:]
    }

    /// Finishes a move: removes the old files whose copy is still the same. Returns the ones it left.
    public func removeOld() -> [String] {
        let manager = FileManager.default
        func place(_ url: URL) -> String { url.resolvingSymlinksInPath().standardizedFileURL.path.lowercased() }
        // With one folder inside the other, an old place can be a new one too.
        let inUse = Set(moved.values.map { place(to.appending(path: $0)) })
        var left: [String] = []
        for (path, target) in moved.sorted(by: { $0.key < $1.key }) {
            let old = from.appending(path: path)
            guard !inUse.contains(place(old)),
                  manager.contentsEqual(atPath: old.path, andPath: to.appending(path: target).path),
                  remove(path, in: from) else { left.append(path); continue }
        }
        return left
    }

    @discardableResult
    private func remove(_ path: String, in root: URL) -> Bool {
        let filer = DocumentFiler(root: root)
        do { try FileManager.default.removeItem(at: filer.url(path)) } catch { return false }
        filer.removeEmptyFolders(from: filer.url(path).deletingLastPathComponent())
        return true
    }
}
