import Foundation
import SwiftData
import KeystoneKit

/// M6's checks, one block per story, after M5's.
extension SelfTest {
    static func runM6(_ model: AppModel) {
        runDocumentsFolder(model)
    }

    /// S-057 Choosing another documents folder counts the filed papers it lacks and moves nothing.
    static func runDocumentsFolder(_ model: AppModel) {
        let filer = model.filer
        let filedPaths = model.fetch(Document.self).map(\.path).filter { filer.exists($0) }
        let empty = FileManager.default.temporaryDirectory.appending(path: "keystone-selftest-folder-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: empty) }
        let away = model.documentsFolderChange(to: empty)
        check("S-057 an empty folder counts every filed paper as missing",
              !filedPaths.isEmpty && away.missing >= filedPaths.count && away.losesFiles)
        check("S-057 checking a folder moves nothing", filedPaths.allSatisfy(filer.exists)
              && ((try? FileManager.default.contentsOfDirectory(atPath: empty.path)) ?? ["x"]).isEmpty)
        let here = model.documentsFolderChange(to: model.documentsRoot)
        check("S-057 the current folder has every paper whose file exists", here.filed - here.missing >= filedPaths.count)
    }
}
