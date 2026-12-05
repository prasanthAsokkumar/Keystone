import Foundation
import Testing
@testable import KeystoneKit

@Suite("Filing documents")
struct DocumentFilingTests {
    private func tempRoot() -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "keystone-docs-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func file(_ text: String, in folder: URL, named name: String = "scan.PDF") -> URL {
        let url = folder.appending(path: name)
        try? Data(text.utf8).write(to: url)
        return url
    }

    @Test func pathFollowsPersonYearTypeDateTitle() {
        #expect(DocumentFiler.plannedPath(kind: .bill, title: "Dentist Basel", date: Day(2026, 3, 4), person: "Anna", fileExtension: "PDF")
                == "Anna/2026/Bills/2026-03-04 Dentist Basel.pdf")
        #expect(DocumentFiler.plannedPath(kind: .policy, title: "", date: Day(2026, 1, 1), person: nil, fileExtension: "jpg")
                == "Household/2026/Policies/2026-01-01 Policy.jpg")
        #expect(DocumentFiler.plannedPath(kind: .other, title: "a/b: c?", date: Day(2026, 1, 1), person: " ", fileExtension: "")
                == "Household/2026/Other/2026-01-01 a-b- c-")
    }

    @Test func aNameClashGetsANumber() throws {
        let root = tempRoot(), source = tempRoot()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: source) }
        let filer = DocumentFiler(root: root)
        let first = try filer.add(file("one", in: source), kind: .letter, title: "Gemeinde", date: Day(2026, 5, 1), person: "Lukas")
        let second = try filer.add(file("two", in: source), kind: .letter, title: "Gemeinde", date: Day(2026, 5, 1), person: "Lukas")
        #expect(first == "Lukas/2026/Letters/2026-05-01 Gemeinde.pdf")
        #expect(second == "Lukas/2026/Letters/2026-05-01 Gemeinde (2).pdf")
        #expect(filer.exists(first) && filer.exists(second))
    }

    @Test func deletedFilesGoToDeletedAndCanComeBack() throws {
        let root = tempRoot(), source = tempRoot()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: source) }
        let filer = DocumentFiler(root: root)
        let path = try filer.add(file("bill", in: source), kind: .bill, title: "Swisscom", date: Day(2026, 2, 1), person: nil)
        let deleted = try #require(try filer.delete(path))
        #expect(deleted == "Deleted/2026-02-01 Swisscom.pdf")
        #expect(!filer.exists(path) && filer.exists(deleted))
        // The empty Household/2026/Bills folders are gone.
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "Household").path))
        let back = try filer.restore(deleted, to: path)
        #expect(back == path && filer.exists(path))
    }

    @Test func refileMovesOnlyWhenDetailsChange() throws {
        let root = tempRoot(), source = tempRoot()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: source) }
        let filer = DocumentFiler(root: root)
        let path = try filer.add(file("x1", in: source), kind: .bill, title: "Rent", date: Day(2026, 2, 1), person: "Anna")
        #expect(try filer.refile(path, kind: .bill, title: "Rent", date: Day(2026, 2, 1), person: "Anna") == path)
        let moved = try filer.refile(path, kind: .bill, title: "Rent", date: Day(2026, 2, 1), person: "Sofia")
        #expect(moved == "Sofia/2026/Bills/2026-02-01 Rent.pdf" && filer.exists(moved) && !filer.exists(path))
        #expect(DocumentFiler.samePlace("A/2026/Bills/2026-02-01 Rent.pdf", "A/2026/Bills/2026-02-01 Rent (2).pdf"))
    }

    @Test func defaultFolderIsDocumentsKeystone() {
        let home = URL(fileURLWithPath: "/Users/someone")
        #expect(DocumentFiler.defaultRoot(home: home).path == "/Users/someone/Documents/Keystone")
    }

    @Test func sameFileSameHash() {
        let folder = tempRoot()
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = file("same", in: folder, named: "a.pdf"), b = file("same", in: folder, named: "b.pdf"), c = file("other", in: folder, named: "c.pdf")
        #expect(DocumentFiler.hash(of: a) == DocumentFiler.hash(of: b))
        #expect(DocumentFiler.hash(of: a) != DocumentFiler.hash(of: c))
    }
}
