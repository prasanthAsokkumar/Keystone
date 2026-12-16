import Foundation
import Testing
@testable import KeystoneKit

/// S-069: every test looks at real files in a temporary folder.
final class FolderTransferTests {
    let base = FileManager.default.temporaryDirectory.appending(path: "keystone-transfer-tests-\(UUID().uuidString)")
    var old: URL { base.appending(path: "Old") }
    var new: URL { base.appending(path: "New") }
    let bill = "Lukas/2026/Bill/2026-03-01 Electricity.pdf", letter = "Household/2026/Letter/2026-04-02 Gemeinde.pdf"

    deinit { try? FileManager.default.removeItem(at: base) }

    func write(_ root: URL, _ path: String, _ text: String) throws {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    func read(_ root: URL, _ path: String) -> String? { try? String(contentsOf: root.appending(path: path), encoding: .utf8) }
    func all(_ root: URL) -> [String] {
        (FileManager.default.enumerator(atPath: root.path)?.compactMap { $0 as? String } ?? [])
            .filter { var folder: ObjCBool = false
                return FileManager.default.fileExists(atPath: root.appending(path: $0).path, isDirectory: &folder) && !folder.boolValue }.sorted()
    }
    func setUp() throws {
        try write(old, bill, "electricity")
        try write(old, letter, "letter")
        try write(old, "Inbox/Scan.pdf", "scan")
        try write(old, "Deleted/Old.pdf", "deleted")
        try write(old, "Backups/Keystone-2026-12-01-0800.store", "backup")
        try write(old, "My own notes.txt", "mine")
    }
    func transfer(to target: URL? = nil) throws -> FolderTransfer {
        var transfer = FolderTransfer(from: old, to: target ?? new)
        let files = transfer.files(filed: [bill, letter, "", "Lukas/2026/Bill/gone.pdf"])
        try transfer.check(files.papers + files.others)
        for path in files.papers + files.others { try transfer.copy(path) }
        return transfer
    }

    @Test func onlyKeystonesFilesAreCounted() throws {
        try setUp()
        try write(old, "Inbox/.DS_Store", "x")
        let files = FolderTransfer(from: old, to: new).files(filed: [bill, letter, bill, "", "gone.pdf", "../outside.pdf"])
        #expect(files.papers == [bill, letter])
        #expect(files.others == ["Backups/Keystone-2026-12-01-0800.store", "Deleted/Old.pdf", "Inbox/Scan.pdf"])
    }

    @Test func aCopyLeavesTheOldFolderAsItWas() throws {
        try setUp()
        let before = all(old)
        let transfer = try transfer()
        #expect(transfer.moved.count == 5 && transfer.moved[bill] == bill)
        #expect(read(new, bill) == "electricity" && read(new, "Inbox/Scan.pdf") == "scan")
        #expect(all(old) == before && all(new).count == 5)
    }

    @Test func aMoveRemovesOnlyWhatItBrought() throws {
        try setUp()
        let left = try transfer().removeOld()
        #expect(left.isEmpty)
        #expect(all(old) == ["My own notes.txt"])
        #expect(!FileManager.default.fileExists(atPath: old.appending(path: "Lukas").path), "empty folders go too")
        #expect(read(new, letter) == "letter")
    }

    @Test func filesAlreadyThereAreKept() throws {
        try setUp()
        try write(new, bill, "electricity")
        try write(new, letter, "another letter")
        var transfer = try transfer()
        #expect(transfer.moved[bill] == bill, "the same file isn't copied again")
        let numbered = "Household/2026/Letter/2026-04-02 Gemeinde (2).pdf"
        #expect(transfer.moved[letter] == numbered)
        #expect(read(new, letter) == "another letter" && read(new, numbered) == "letter")
        transfer.takeBack()
        #expect(all(new) == [bill, letter].sorted(), "taking back removes only its own copies")
    }

    @Test func aFileChangedSinceTheCopyIsNotRemoved() throws {
        try setUp()
        let transfer = try transfer()
        try write(old, bill, "electricity, corrected")
        #expect(transfer.removeOld() == [bill])
        #expect(read(old, bill) == "electricity, corrected")
    }

    @Test func aFailedCopyNamesTheFileAndLeavesNoPart() throws {
        try setUp()
        var transfer = FolderTransfer(from: old, to: new)
        try transfer.copy(bill)
        try write(new, "Household", "a file where a folder must go")
        #expect(throws: FolderTransfer.Failure.file(letter)) { try transfer.copy(letter) }
        transfer.takeBack()
        #expect(all(new) == ["Household"] && read(old, bill) == "electricity")
    }

    @Test func aFolderInsideTheOtherLosesNothing() throws {
        // The new folder is inside the old one, where a paper already has the name another will get.
        let inner = old.appending(path: "Lukas")
        try write(old, "a.pdf", "same")
        try write(old, "Lukas/a.pdf", "same")
        var transfer = FolderTransfer(from: old, to: inner)
        for path in ["a.pdf", "Lukas/a.pdf"] { try transfer.copy(path) }
        _ = transfer.removeOld()
        for target in transfer.moved.values { #expect(read(inner, target) == "same") }
    }

    @Test func impossibleFoldersAreRefused() throws {
        try setUp()
        #expect(throws: FolderTransfer.Failure.insideOwnFolder) { try transfer(to: old.appending(path: "inbox/New")) }
        try write(base, "File", "not a folder")
        #expect(throws: FolderTransfer.Failure.notWritable) { try transfer(to: base.appending(path: "File")) }
        #expect(FolderTransfer(from: old, to: base.appending(path: "New/../Old")).isSameFolder)
        #expect(!FolderTransfer(from: old, to: new).isSameFolder)
    }

    @Test func aPaperThatLeftMeanwhileIsNotBroughtTwice() throws {
        try setUp()
        var transfer = try transfer()
        transfer.forget(allBut: [bill])
        #expect(all(new) == [bill] && transfer.moved == [bill: bill])
    }
}
