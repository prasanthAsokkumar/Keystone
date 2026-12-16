import Foundation
import KeystoneKit

/// Choosing another documents folder (S-057), and bringing the files along (S-069).
extension AppModel {
    enum FolderFiles { case move, copy }

    /// Files on their way to the new folder.
    struct FolderProgress: Equatable {
        var done = 0
        var total = 0
        var isStopping = false
    }

    /// What the last change of folder did, shown in Settings.
    struct FolderResult: Equatable {
        let text: String
        var isProblem = false
    }

    /// What there is to ask before switching.
    struct FolderQuestion {
        let url: URL?
        let change: DocumentsFolderChange
        /// Filed papers, and scans, deleted papers and backups, that are in the folder now.
        let papers: Int
        let others: Int
        var hasFiles: Bool { papers + others > 0 }
    }

    private func root(_ url: URL?) -> URL { url.map { Store.documentsRoot(setting: $0.path(percentEncoded: false)) } ?? Store.documentsRoot(setting: "") }

    /// Sets the documents folder and leaves every file where it is; nil goes back to `~/Documents/Keystone`.
    func setDocumentsFolder(_ url: URL?) {
        // What Undo would bring back belongs to the old folder, and so does a scan in an open form.
        undoManager?.removeAllActions()
        notice = nil
        if documentForm != nil { closeForms() }
        bulkImport = nil
        settings.documentsFolder = url?.path(percentEncoded: false) ?? ""
        save()
        backupVersion += 1
        checkInbox()
    }

    /// What switching to this folder means for papers already filed. Moves nothing.
    func documentsFolderChange(to url: URL?) -> DocumentsFolderChange {
        DocumentsFolderChange.check(paths: fetch(Document.self).map(\.path), newRoot: root(url))
    }

    /// Nil when there is nothing to ask: the same folder, or no files in the old one and none missing in the new.
    func folderQuestion(for url: URL?) -> FolderQuestion? {
        let transfer = FolderTransfer(from: documentsRoot, to: root(url))
        guard !transfer.isSameFolder else { return nil }
        let files = transfer.files(filed: fetch(Document.self).map(\.path)), change = documentsFolderChange(to: url)
        let question = FolderQuestion(url: url, change: change, papers: files.papers.count, others: files.others.count)
        return question.hasFiles || change.losesFiles ? question : nil
    }

    /// Copies Keystone's files to the new folder, switches to it, and for a move removes the old ones. When a file can't
    /// be copied, or the user stops, the folder stays the old one and the copies are taken back.
    func changeDocumentsFolder(to url: URL?, files how: FolderFiles) async {
        guard folderProgress == nil else { return }
        folderResult = nil
        folderProgress = FolderProgress()
        defer { folderProgress = nil }
        while isBackingUp { try? await Task.sleep(for: .milliseconds(200)) }
        var transfer = FolderTransfer(from: documentsRoot, to: root(url))
        do {
            var isChecked = false
            while true {
                // Looked at again after each round: papers can be filed, renamed or deleted meanwhile. The last look and
                // the switch happen in one go.
                let found = transfer.files(filed: fetch(Document.self).map(\.path)), all = found.papers + found.others
                transfer.forget(allBut: all)
                let waiting = all.filter { transfer.moved[$0] == nil }
                if waiting.isEmpty, isChecked { break }
                if !isChecked { try transfer.check(all) }
                isChecked = true
                folderProgress?.total = all.count
                for path in waiting {
                    if folderProgress?.isStopping == true { throw CancellationError() }
                    // Renamed or filed elsewhere since the round began.
                    guard FileManager.default.fileExists(atPath: transfer.from.appending(path: path).path) else { continue }
                    let before = transfer
                    transfer = try await Task.detached(priority: .userInitiated) {
                        var next = before
                        try next.copy(path)
                        return next
                    }.value
                    folderProgress?.done = transfer.moved.count
                }
            }
        } catch {
            transfer.takeBack()
            folderResult = FolderResult(text: Self.folderProblem(error), isProblem: !(error is CancellationError))
            return
        }
        for document in fetch(Document.self) {
            if let new = transfer.moved[document.path], new != document.path { document.path = new }
        }
        setDocumentsFolder(url)
        let count = transfer.moved.count
        guard how == .move else {
            folderResult = FolderResult(text: Formats.inflected(AttributedString(localized: "Copied ^[\(count) file](inflect: true) to the new folder.")))
            return
        }
        let finished = transfer
        let left = await Task.detached(priority: .userInitiated) { finished.removeOld() }.value
        folderResult = left.isEmpty
            ? FolderResult(text: Formats.inflected(AttributedString(localized: "Moved ^[\(count) file](inflect: true) to the new folder.")))
            : FolderResult(text: Formats.inflected(AttributedString(localized: "The files are in the new folder, but ^[\(left.count) file](inflect: true) couldn’t be removed from the old one.")), isProblem: true)
    }

    private static func folderProblem(_ error: Error) -> String {
        switch error {
        case is CancellationError:
            String(localized: "Stopped. The documents folder is still the old one.")
        case FolderTransfer.Failure.noRoom:
            String(localized: "There isn’t enough space for the files there. The documents folder is still the old one.")
        case FolderTransfer.Failure.insideOwnFolder:
            String(localized: "This folder is inside Keystone’s Inbox, Deleted or Backups folder. Choose another one.")
        case FolderTransfer.Failure.file(let path):
            String(localized: "“\((path as NSString).lastPathComponent)” couldn’t be copied. Nothing was moved, and the documents folder is still the old one.")
        default:
            String(localized: "Keystone can’t save files in this folder. The documents folder is still the old one.")
        }
    }
}
