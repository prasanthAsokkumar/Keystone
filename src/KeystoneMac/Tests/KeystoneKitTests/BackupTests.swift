import Foundation
import SQLite3
import Testing
@testable import KeystoneKit

struct BackupTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "keystone-backup-tests-\(UUID().uuidString)")

    func date(_ text: String) -> Date { Backups.date(of: "Keystone-\(text).store")! }

    /// A small database with one row saying `value`, in write-ahead-log mode like SwiftData's.
    func makeStore(_ name: String, value: String) -> URL {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        var db: OpaquePointer?
        sqlite3_open(url.path, &db)
        sqlite3_exec(db, "PRAGMA journal_mode=WAL; CREATE TABLE t(v TEXT); INSERT INTO t VALUES('\(value)');", nil, nil, nil)
        sqlite3_close(db)
        return url
    }

    func value(in url: URL) -> String? {
        var db: OpaquePointer?
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement); sqlite3_close(db) }
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, "SELECT v FROM t", -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: text)
    }

    @Test func namesCarryTheirDate() {
        let when = date("2026-12-06-0930")
        #expect(Backups.fileName(at: when) == "Keystone-2026-12-06-0930.store")
        #expect(Backups.date(of: "notes.txt") == nil)
    }

    @Test func oneBackupADay() {
        let morning = date("2026-12-06-0930")
        #expect(!Backups.isDue([morning], now: date("2026-12-06-2300")))
        #expect(Backups.isDue([morning], now: date("2026-12-07-0001")))
        #expect(Backups.isDue([], now: morning))
    }

    @Test func thirtyAreKept() {
        let days = (0..<32).map { Backups.fileName(at: date("2026-10-01-0800").addingTimeInterval(Double($0) * 86_400)) }
        #expect(Backups.surplus(days + ["other.txt"]) == [days[1], days[0]])
        #expect(Backups.surplus(Array(days.prefix(30))).isEmpty)
    }

    @Test func aBackupIsAWholeCopy() throws {
        let store = makeStore("Keystone.store", value: "today")
        let copy = try Backups.backUp(store, into: folder.appending(path: "Backups"), now: date("2026-12-06-0930"))
        #expect(copy.lastPathComponent == "Keystone-2026-12-06-0930.store")
        #expect(value(in: copy) == "today")
        #expect(!FileManager.default.fileExists(atPath: copy.path + "-wal"))
        #expect(!FileManager.default.fileExists(atPath: copy.path + "-shm"))
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func restoreBacksUpTheCurrentDataFirst() throws {
        let backups = folder.appending(path: "Backups")
        let store = makeStore("Keystone.store", value: "yesterday")
        let old = try Backups.backUp(store, into: backups, now: date("2026-12-05-0930"))
        try? FileManager.default.removeItem(at: store)
        _ = makeStore("Keystone.store", value: "today")
        try "\(old.path)\n".write(to: Backups.pendingFile(for: store), atomically: true, encoding: .utf8)
        #expect(Backups.applyPending(to: store, backupsFolder: backups, now: date("2026-12-06-1000")))
        #expect(value(in: store) == "yesterday")
        #expect(value(in: backups.appending(path: "Keystone-2026-12-06-1000.store")) == "today")
        #expect(!FileManager.default.fileExists(atPath: Backups.pendingFile(for: store).path))
        #expect(!Backups.applyPending(to: store, backupsFolder: backups))   // the note is used once
        try? FileManager.default.removeItem(at: folder)
    }
}
