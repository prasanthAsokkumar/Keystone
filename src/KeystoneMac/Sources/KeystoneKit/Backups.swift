import Foundation
import SQLite3

/// Daily copies of the database (S-052): `Keystone-2026-12-06-0930.store` in the documents folder's Backups,
/// one a day, the last 30 kept.
public enum Backups {
    public static let kept = 30
    static let prefix = "Keystone-"
    static let suffix = ".store"

    public enum Failure: Error, Equatable {
        case open(String), copy(String)
    }

    private static func formatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        return formatter
    }

    public static func fileName(at date: Date) -> String {
        prefix + formatter().string(from: date) + suffix
    }

    /// When a backup was made, from its name; nil for other files.
    public static func date(of name: String) -> Date? {
        guard name.hasPrefix(prefix), name.hasSuffix(suffix) else { return nil }
        return formatter().date(from: String(name.dropFirst(prefix.count).dropLast(suffix.count)))
    }

    /// The backups in a folder, newest first.
    public static func list(in folder: URL) -> [(url: URL, date: Date)] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.compactMap { name in date(of: name).map { (folder.appending(path: name), $0) } }
            .sorted { $0.date > $1.date }
    }

    /// No backup yet on `now`'s day.
    public static func isDue(_ dates: [Date], now: Date, calendar: Calendar = .current) -> Bool {
        !dates.contains { calendar.isDate($0, inSameDayAs: now) }
    }

    /// The names beyond the newest `kept`.
    public static func surplus(_ names: [String], kept: Int = kept) -> [String] {
        names.compactMap { name in date(of: name).map { (name, $0) } }
            .sorted { $0.1 > $1.1 }.dropFirst(kept).map(\.0)
    }

    /// Copies a SQLite database with SQLite's backup API, which gives a whole, consistent copy even while the app
    /// has the database open (its write-ahead log included).
    public static func copy(_ source: URL, to destination: URL) throws {
        try sqliteCopy(source, to: destination)
        // Leaving write-ahead mode can leave an empty shared-memory file behind; without a log it holds nothing.
        let fm = FileManager.default
        if !fm.fileExists(atPath: destination.path + "-wal") { try? fm.removeItem(atPath: destination.path + "-shm") }
    }

    private static func sqliteCopy(_ source: URL, to destination: URL) throws {
        var from: OpaquePointer?
        var to: OpaquePointer?
        guard sqlite3_open_v2(source.path, &from, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let from else {
            sqlite3_close(from)
            throw Failure.open(source.lastPathComponent)
        }
        defer { sqlite3_close(from) }
        try? FileManager.default.removeItem(at: destination)
        guard sqlite3_open_v2(destination.path, &to, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK, let to else {
            sqlite3_close(to)
            throw Failure.open(destination.lastPathComponent)
        }
        defer { sqlite3_close(to) }
        guard let backup = sqlite3_backup_init(to, "main", from, "main") else { throw Failure.copy(String(cString: sqlite3_errmsg(to))) }
        let step = sqlite3_backup_step(backup, -1)
        sqlite3_backup_finish(backup)
        guard step == SQLITE_DONE else { throw Failure.copy(String(cString: sqlite3_errmsg(to))) }
        // One self-contained file: no write-ahead log next to the copy.
        sqlite3_exec(to, "PRAGMA journal_mode=DELETE", nil, nil, nil)
    }

    /// Makes today's backup of `store` in `folder` and removes the oldest beyond 30. Returns the new copy.
    @discardableResult
    public static func backUp(_ store: URL, into folder: URL, now: Date = .now) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appending(path: fileName(at: now))
        try copy(store, to: target)
        let names = list(in: folder).map { $0.url.lastPathComponent }
        for name in surplus(names) { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
        return target
    }

    /// Puts a backup in place of the store, after backing up what is there now (so a restore can be undone by
    /// restoring that copy). Run before the database is opened.
    @discardableResult
    public static func restore(_ backup: URL, to store: URL, backupsFolder: URL, now: Date = .now) throws -> URL? {
        let fm = FileManager.default
        let current = fm.fileExists(atPath: store.path) ? try backUp(store, into: backupsFolder, now: now) : nil
        for suffix in ["", "-wal", "-shm"] { try? fm.removeItem(atPath: store.path + suffix) }
        try copy(backup, to: store)
        return current
    }

    // MARK: A restore waiting for the next launch

    /// The note next to the store that names the backup to restore at the next launch.
    public static func pendingFile(for store: URL) -> URL {
        store.deletingLastPathComponent().appending(path: store.lastPathComponent + ".restore")
    }

    /// At launch, before the database opens: restores the backup a note asks for, then removes the note. The current
    /// data is backed up next to the chosen copy (the documents folder setting is inside the database, not read yet).
    @discardableResult
    public static func applyPending(to store: URL, backupsFolder: URL? = nil, now: Date = .now) -> Bool {
        let note = pendingFile(for: store)
        guard let path = try? String(contentsOf: note, encoding: .utf8) else { return false }
        try? FileManager.default.removeItem(at: note)
        let backup = URL(fileURLWithPath: path.trimmingCharacters(in: .whitespacesAndNewlines))
        guard FileManager.default.fileExists(atPath: backup.path) else { return false }
        return (try? restore(backup, to: store, backupsFolder: backupsFolder ?? backup.deletingLastPathComponent(), now: now)) != nil
    }
}
