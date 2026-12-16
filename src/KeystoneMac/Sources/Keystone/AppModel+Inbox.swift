import AppKit
import Foundation
import KeystoneKit

/// Phone scans saved into the documents folder's Inbox (S-053): offered for filing, gone from the inbox once filed.
extension AppModel {
    var inboxFolder: URL { Inbox.folder(in: documentsRoot) }

    /// Looks in the inbox: copies of papers already filed move to `Deleted/`, the rest wait in `inboxFiles`.
    func checkInbox(now: Date = .now) {
        guard folderProgress == nil else { return } // its files are on their way (S-069)
        try? FileManager.default.createDirectory(at: inboxFolder, withIntermediateDirectories: true)
        let ready = Inbox.ready(in: inboxFolder, now: now)
        let filed = Set(fetch(Document.self).map(\.fileHash).filter { !$0.isEmpty })
        let sorted = Inbox.sort(ready, filedHashes: filed)
        let filer = filer
        let discarded = sorted.filedAlready.filter { Inbox.discard($0, filer: filer) != nil }
        if !discarded.isEmpty {
            notice = Notice(text: discarded.count == 1
                ? String(localized: "“\(discarded[0].lastPathComponent)” in the inbox is already filed. It’s in the Deleted folder.")
                : String(localized: "\(discarded.count) files in the inbox are already filed. They’re in the Deleted folder."))
        }
        if inboxFiles != sorted.offer { inboxFiles = sorted.offer }
        readInbox()
    }

    /// Checks the inbox every few seconds; a directory listing is cheap, and a scan synced from the phone shows up
    /// without the user doing anything.
    func watchInbox() {
        inboxTask?.cancel()
        inboxTask = Task {
            while !Task.isCancelled {
                if !isLocked, !isRestricted { checkInbox() }
                try? await Task.sleep(for: .seconds(Inbox.settleSeconds))
            }
        }
    }

    /// Shows the scans with what Keystone prepared for each (S-068).
    func reviewInbox() {
        guard !isRestricted else { return }
        closeForms()
        show(.inbox)
        checkInbox()
    }

    /// Files dropped on the Inbox tab join the scans: copied, so the originals stay where they are.
    func addToInbox(_ files: [URL]) {
        try? FileManager.default.createDirectory(at: inboxFolder, withIntermediateDirectories: true)
        for file in files {
            let access = file.startAccessingSecurityScopedResource()
            defer { if access { file.stopAccessingSecurityScopedResource() } }
            let path = filer.freePath("\(Inbox.folderName)/\(file.lastPathComponent)", current: nil)
            do { try FileManager.default.copyItem(at: file, to: filer.url(path)) } catch {
                notice = Notice(text: String(localized: "Keystone could not add “\(file.lastPathComponent)” to the inbox: \(error.localizedDescription)"))
            }
        }
        checkInbox()
    }

    /// After a scan is filed, the copy in the documents folder is the one kept.
    func removeFromInbox(_ file: URL) {
        guard Inbox.contains(file, root: documentsRoot) else { return }
        Inbox.remove(file, root: documentsRoot)
        inboxFiles.removeAll { $0 == file }
        mail.removeAll { $0.file == file }
    }

    func showInboxInFinder() {
        try? FileManager.default.createDirectory(at: inboxFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(inboxFolder)
    }

    /// "2 scans in the inbox", for the Overview and the Documents page.
    var inboxTitle: String {
        Formats.inflected(AttributedString(localized: "^[\(inboxFiles.count) scan](inflect: true) in the inbox"))
    }
}
