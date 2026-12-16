import Foundation
import KeystoneKit

/// S-069: the documents folder changes and its files come along. Only between temporary folders.
extension SelfTest {
    static func runFolderTransfer(_ model: AppModel) async {
        let base = URL(fileURLWithPath: "/tmp/keystone-selftest-move-\(UUID().uuidString)"), first = model.documentsRoot
        let copyTo = base.appending(path: "Copy"), moveTo = base.appending(path: "Move")
        defer { try? FileManager.default.removeItem(at: base) }
        func opens(_ root: URL) -> Int { model.fetch(Document.self).filter { DocumentFiler(root: root).exists($0.path) }.count }
        try? FileManager.default.createDirectory(at: model.inboxFolder, withIntermediateDirectories: true)
        try? Data("selftest transfer".utf8).write(to: model.inboxFolder.appending(path: "Selftest transfer.txt"))
        let filed = opens(first)

        let question = model.folderQuestion(for: copyTo)
        check("S-069 another folder asks about the files", question?.papers == filed && (question?.others ?? 0) > 0 && question?.change.losesFiles == true)
        check("S-069 the same folder asks nothing", model.folderQuestion(for: first) == nil)

        await model.changeDocumentsFolder(to: copyTo, files: .copy)
        check("S-069 Copy switches, and both folders have every paper", filed > 0 && model.documentsRoot.path == copyTo.path
              && opens(copyTo) == filed && opens(first) == filed && model.folderResult?.isProblem == false && model.folderProgress == nil)

        // Another file already has the name of a paper in the next folder.
        if let paper = model.fetch(Document.self).first(where: { model.filer.exists($0.path) }) {
            let taken = moveTo.appending(path: paper.path), name = paper.path, bytes = try? Data(contentsOf: model.filer.url(name))
            try? FileManager.default.createDirectory(at: taken.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data("someone else's".utf8).write(to: taken)
            await model.changeDocumentsFolder(to: moveTo, files: .move)
            check("S-069 Move takes every paper and the scans along", model.documentsRoot.path == moveTo.path && opens(moveTo) == filed
                  && FileManager.default.fileExists(atPath: model.inboxFolder.appending(path: "Selftest transfer.txt").path))
            check("S-069 Move leaves nothing behind", !DocumentFiler(root: copyTo).exists(name)
                  && !FileManager.default.fileExists(atPath: copyTo.appending(path: "Inbox/Selftest transfer.txt").path))
            check("S-069 a taken name is kept, and the paper opens under its new one", paper.path != name
                  && (try? Data(contentsOf: model.filer.url(paper.path))) == bytes && (try? String(contentsOf: taken, encoding: .utf8)) == "someone else's")
            paper.path = name
        }

        // A folder that can't be used changes nothing.
        let blocked = base.appending(path: "File")
        try? Data("x".utf8).write(to: blocked)
        await model.changeDocumentsFolder(to: blocked, files: .move)
        check("S-069 a folder that can't be used changes nothing", model.documentsRoot.path == moveTo.path && model.folderResult?.isProblem == true)

        model.folderResult = nil
        model.setDocumentsFolder(nil)
        try? FileManager.default.removeItem(at: model.inboxFolder.appending(path: "Selftest transfer.txt"))
        model.checkInbox()
        check("S-069 Use Default goes back, and the copies left there open", opens(first) == filed)
    }
}
