import Foundation
import SwiftData
import KeystoneKit

/// M5's checks, one block per story, after M4's.
extension SelfTest {
    static func runM5(_ model: AppModel) async {
        await runLock(model)
        await runAccess(model)
        await runPhones(model)
        await runBackup(model)
        await runInbox(model)
    }

    /// S-052 Backups in the self-test store's documents folder; the restore stops before the restart.
    static func runBackup(_ model: AppModel) async {
        for backup in model.backups { try? FileManager.default.removeItem(at: backup.url) }
        let morning = Calendar.current.date(bySettingHour: 9, minute: 30, second: 0, of: .now)!
        let made = await model.backUpNow(now: morning)
        check("S-052 Back Up Now copies the data into the documents folder's Backups",
              made && model.backups.count == 1 && model.backupsFolder.path.hasPrefix(model.documentsRoot.path))
        await model.backUpIfDue(now: morning.addingTimeInterval(3600))
        check("S-052 one backup a day", model.backups.count == 1)
        if let backup = model.backups.first?.url {
            model.restore(backup, relaunch: false)
            let note = Backups.pendingFile(for: Store.url)
            check("S-052 Restore leaves the note for the next launch",
                  (try? String(contentsOf: note, encoding: .utf8)) == backup.path)
            try? FileManager.default.removeItem(at: note)
        }
        for backup in model.backups { try? FileManager.default.removeItem(at: backup.url) }
    }

    /// S-051 The app lock, with the in-memory authenticator (no prompt).
    static func runLock(_ model: AppModel) async {
        guard let touch = model.authenticator as? MemoryAuthenticator else {
            check("S-051 the self-test uses the in-memory authenticator", false)
            return
        }
        model.lock()
        check("S-051 ⌘L does nothing while the lock is off", !model.isLocked)
        touch.answer = false
        let refused = await model.setLock(on: true)
        check("S-051 the lock stays off when Touch ID isn't confirmed", !refused && !model.isLockOn)
        touch.answer = true
        _ = await model.setLock(on: true)
        model.statementReview = StatementReview(fileName: "Selftest.csv", rows: [])
        model.lock()
        check("S-051 ⌘L locks and closes open sheets", model.isLocked && model.statementReview == nil)
        let documents = model.fetch(Document.self).count
        let file = FileManager.default.temporaryDirectory.appending(path: "keystone-selftest-locked.pdf")
        try? Data("selftest locked drop".utf8).write(to: file)
        model.closeForms()
        model.receive(files: [file])
        check("S-051 drops are refused while locked", !model.isFormOpen && model.bulkImport == nil
              && model.fetch(Document.self).count == documents)
        touch.answer = false
        await model.unlock()
        check("S-051 a failed Touch ID keeps it locked", model.isLocked)
        touch.answer = true
        let asked = touch.asked
        await model.unlock()
        check("S-051 Touch ID opens it", !model.isLocked && touch.asked == asked + 1)
        _ = await model.setLock(on: false)
        model.lock()
        check("S-051 with the lock off again, nothing locks", !model.isLocked && !model.isLockOn)
    }

    /// S-053 Scans in the inbox: offered once settled, filed through the usual form, then gone from the inbox.
    static func runInbox(_ model: AppModel) async {
        let inbox = model.inboxFolder
        try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let later = Date.now.addingTimeInterval(60)
        let scan = inbox.appending(path: "Selftest scan \(UUID().uuidString.prefix(6)).pdf")
        try? Data("Selftest scan from the Gemeinde Basel \(UUID())".utf8).write(to: scan)
        model.checkInbox()
        check("S-053 a scan still being written waits", !model.inboxFiles.contains(scan))
        model.checkInbox(now: later)
        check("S-053 a settled scan is offered", model.inboxFiles.contains(scan)
              && model.needsAttention().contains { $0.kind == .inbox })

        model.receive(files: [scan])
        model.documentForm?.title = "Selftest inbox letter"
        model.documentForm?.kind = .letter
        let filed = model.saveDocumentForm()
        check("S-053 a filed scan leaves the inbox", filed != nil && !FileManager.default.fileExists(atPath: scan.path)
              && !model.inboxFiles.contains(scan) && model.filer.exists(filed?.path ?? ""))

        // The same scan again: already filed, so it goes to Deleted and isn't offered.
        if let filed {
            let again = inbox.appending(path: "Selftest scan again.pdf")
            try? FileManager.default.copyItem(at: model.filer.url(filed.path), to: again)
            model.checkInbox(now: later)
            let deleted = model.documentsRoot.appending(path: DocumentFiler.deletedFolder).appending(path: again.lastPathComponent)
            check("S-053 an inbox copy of a filed scan goes to Deleted", !model.inboxFiles.contains(again)
                  && !FileManager.default.fileExists(atPath: again.path) && FileManager.default.fileExists(atPath: deleted.path))
            try? FileManager.default.removeItem(at: deleted)
            model.notice = nil
            model.delete([filed])
            model.notice = nil
        }
    }
}
