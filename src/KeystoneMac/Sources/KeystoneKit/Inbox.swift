import Foundation

/// The documents folder's Inbox (S-053): a phone's scanner app saves there, and Keystone offers each file for filing.
public enum Inbox {
    public static let folderName = "Inbox"
    /// A file still being written (a sync in progress) is left alone until it hasn't changed for this long.
    public static let settleSeconds: TimeInterval = 5

    public static func folder(in root: URL) -> URL {
        root.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// Whether a file in the inbox is ready to offer: not hidden, not a download or sync placeholder, settled.
    public static func isReady(name: String, modified: Date, now: Date) -> Bool {
        guard !name.hasPrefix("."), !name.hasPrefix("~$") else { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        guard !["tmp", "part", "partial", "download", "crdownload", "icloud"].contains(ext) else { return false }
        return now.timeIntervalSince(modified) >= settleSeconds
    }

    /// The files ready in the inbox, oldest first, so they're offered in the order they were scanned.
    public static func ready(in folder: URL, now: Date = .now) -> [URL] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        return urls.compactMap { listed -> (URL, Date)? in
            // Named through `folder` as given, so "/tmp/…" stays "/tmp/…" and not "/private/tmp/…".
            let url = folder.appending(path: listed.lastPathComponent)
            guard let values = try? listed.resourceValues(forKeys: Set(keys)), values.isRegularFile == true,
                  let modified = values.contentModificationDate,
                  isReady(name: url.lastPathComponent, modified: modified, now: now) else { return nil }
            return (url, modified)
        }
        .sorted { $0.1 == $1.1 ? $0.0.lastPathComponent < $1.0.lastPathComponent : $0.1 < $1.1 }
        .map(\.0)
    }

    /// Splits the ready files: copies of papers already filed (same bytes) go to `Deleted/`, the rest are offered.
    public static func sort(_ files: [URL], filedHashes: Set<String>) -> (offer: [URL], filedAlready: [URL]) {
        var offer: [URL] = [], filedAlready: [URL] = []
        for file in files {
            if let hash = DocumentFiler.hash(of: file), filedHashes.contains(hash) { filedAlready.append(file) } else { offer.append(file) }
        }
        return (offer, filedAlready)
    }

    /// Whether a file sits in the inbox of this documents folder.
    public static func contains(_ file: URL, root: URL) -> Bool {
        file.resolvingSymlinksInPath().deletingLastPathComponent().path == folder(in: root).resolvingSymlinksInPath().path
    }

    /// Takes a filed file out of the inbox: the copy in the documents folder is the one that's kept.
    public static func remove(_ file: URL, root: URL) {
        guard contains(file, root: root) else { return }
        try? FileManager.default.removeItem(at: file)
    }

    /// Moves an inbox copy of a paper already filed into `Deleted/`, never removing it outright. Returns its new path.
    @discardableResult
    public static func discard(_ file: URL, filer: DocumentFiler) -> String? {
        guard contains(file, root: filer.root) else { return nil }
        let path = folderName + "/" + file.lastPathComponent
        let moved: String? = (try? filer.delete(path)) ?? nil
        // Deleting the last file mustn't take the inbox folder away from the phone's scanner app.
        try? FileManager.default.createDirectory(at: folder(in: filer.root), withIntermediateDirectories: true)
        return moved
    }
}
