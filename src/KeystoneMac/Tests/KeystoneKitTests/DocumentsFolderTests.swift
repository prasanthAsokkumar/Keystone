import Foundation
import Testing
@testable import KeystoneKit

struct DocumentsFolderTests {
    let base = FileManager.default.temporaryDirectory.appending(path: "keystone-folder-tests-\(UUID().uuidString)")
    var old: URL { base.appending(path: "Old") }
    var new: URL { base.appending(path: "New") }
    let paths = ["Lukas/2026/Bill/2026-03-01 Electricity.pdf", "Household/2026/Letter/2026-04-02 Gemeinde.pdf", ""]

    func file(_ root: URL, _ path: String, _ text: String) throws {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    @Test func anEmptyNewFolderLosesEveryFiledPaperAndNothingMoves() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try file(old, paths[0], "electricity")
        try file(old, paths[1], "letter")
        try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)

        let change = DocumentsFolderChange.check(paths: paths, newRoot: new)

        #expect(change == DocumentsFolderChange(filed: 2, missing: 2))
        #expect(change.losesFiles)
        // Checking moves nothing: the old folder still has both files, the new one none.
        #expect(DocumentFiler(root: old).exists(paths[0]) && DocumentFiler(root: old).exists(paths[1]))
        #expect(try FileManager.default.contentsOfDirectory(atPath: new.path).isEmpty)
    }

    @Test func aFolderMovedByTheUserKeepsWorkingPaths() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try file(old, paths[0], "electricity")
        try file(old, paths[1], "letter")
        // The user moved the whole folder in Finder (into OneDrive, say), then picked it.
        try FileManager.default.moveItem(at: old, to: new)

        let change = DocumentsFolderChange.check(paths: paths, newRoot: new)

        #expect(change == DocumentsFolderChange(filed: 2, missing: 0))
        #expect(!change.losesFiles)
        #expect(DocumentFiler(root: new).exists(paths[0]))
    }

    @Test func somePapersMissingAreCounted() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try file(new, paths[0], "electricity")
        #expect(DocumentsFolderChange.check(paths: paths, newRoot: new) == DocumentsFolderChange(filed: 2, missing: 1))
    }
}
