import AppKit
import Foundation
import KeystoneKit

/// Daily backups and restore (S-052). A backup copies the database into `<documents>/Backups`; restoring needs the
/// database closed, so it leaves a note and restarts Keystone, which puts the copy in place before opening it.
extension AppModel {
    var backupsFolder: URL { documentsRoot.appending(path: "Backups", directoryHint: .isDirectory) }

    /// Newest first.
    var backups: [(url: URL, date: Date)] { Backups.list(in: backupsFolder) }

    /// Makes a backup now (off the main thread) and keeps the last 30. False when it failed; `backupError` says why.
    @discardableResult
    func backUpNow(now: Date = .now) async -> Bool {
        guard !isBackingUp else { return false }
        isBackingUp = true
        defer { isBackingUp = false }
        saveNotesNow()
        save()
        let store = Store.url, folder = backupsFolder
        do {
            _ = try await Task.detached(priority: .utility) { try Backups.backUp(store, into: folder, now: now) }.value
            backupError = nil
            backupVersion += 1
            return true
        } catch {
            backupError = String(localized: "Keystone couldn’t make a backup in \(folder.path). Check that the documents folder can be written to.")
            return false
        }
    }

    /// The daily backup: at launch and every hour after, when none was made today.
    func backUpIfDue(now: Date = .now) async {
        if Backups.isDue(backups.map(\.date), now: now) { await backUpNow(now: now) }
    }

    func watchBackups() {
        guard backupTask == nil else { return }
        backupTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.backUpIfDue()
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    /// Restore…: leaves the note that names the copy, then restarts Keystone, which backs up the current data and puts
    /// the copy in place before opening the database.
    func restore(_ backup: URL, relaunch: Bool = true) {
        saveNotesNow()
        save()
        do {
            try backup.path.write(to: Backups.pendingFile(for: Store.url), atomically: true, encoding: .utf8)
        } catch {
            backupError = String(localized: "Keystone couldn’t prepare the restore. Nothing was changed.")
            return
        }
        guard relaunch else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.environment = ProcessInfo.processInfo.environment
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    func showBackupsInFinder() {
        try? FileManager.default.createDirectory(at: backupsFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([backups.first?.url ?? backupsFolder])
    }
}
