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

@Suite("Instalments")
struct InstalmentTests {
    @Test func partsAreWhole5CentimesAndTheLastTakesTheRest() {
        let parts = InstalmentPlan.split(total: 1000, count: 3, first: Day(2027, 1, 31))
        #expect(parts.map(\.amount) == [333.30, 333.30, 333.40].map { Decimal(string: "\($0)")! })
        #expect(parts.reduce(Decimal(0)) { $0 + $1.amount } == 1000)
        #expect(parts.map(\.dueDate) == [Day(2027, 1, 31), Day(2027, 2, 28), Day(2027, 3, 31)])
    }

    @Test func everyNMonthsAndClampedCount() {
        let parts = InstalmentPlan.split(total: Decimal(string: "4567.85")!, count: 4, first: Day(2027, 3, 1), everyMonths: 3)
        #expect(parts.map(\.dueDate) == [Day(2027, 3, 1), Day(2027, 6, 1), Day(2027, 9, 1), Day(2027, 12, 1)])
        #expect(parts.dropLast().allSatisfy { $0.amount == Decimal(string: "1141.95")! })
        #expect(parts.last?.amount == Decimal(string: "1142.00")!)
        #expect(InstalmentPlan.split(total: 100, count: 99, first: Day(2027, 1, 1)).count == InstalmentPlan.maxParts)
    }

    @Test func progressUsesNextDueDateAndAmountLeft() {
        let parts: [(dueDate: Day, amount: Decimal, paidOn: Day?)] = [
            (Day(2027, 2, 1), 300, nil), (Day(2027, 1, 1), 300, Day(2027, 1, 1)), (Day(2027, 3, 1), 400, nil),
        ]
        let progress = InstalmentPlan.progress(parts)
        #expect(progress.nextIndex == 1 && progress.nextDueDate == Day(2027, 2, 1) && progress.nextAmount == 300)
        #expect(progress.amountLeft == 700 && !progress.isPaid)
        let allPaid = InstalmentPlan.progress(parts.map { ($0.dueDate, $0.amount, Day(2027, 3, 1)) })
        #expect(allPaid.isPaid && allPaid.amountLeft == 0 && allPaid.nextDueDate == nil)
    }
}

@Suite("Duplicates and guesses")
struct DuplicateTests {
    let filed = [
        PaperFacts(hash: "aaa", reference: "21 00000 00003 13947 14300 09017", sender: "Helsana Versicherungen AG", amount: 412.30, date: Day(2026, 3, 1)),
        PaperFacts(hash: "bbb", sender: "IWB Basel", amount: 286.40, date: Day(2026, 11, 15)),
    ]

    @Test func sameFileWinsFirst() {
        #expect(DuplicateFinder.find(PaperFacts(hash: "bbb"), in: filed)?.match == .sameFile)
        #expect(DuplicateFinder.find(PaperFacts(hash: "bbb"), in: filed)?.index == 1)
    }

    @Test func sameQrReferenceIgnoringSpaces() {
        let paper = PaperFacts(hash: "new", reference: "210000000003139471430009017")
        #expect(DuplicateFinder.find(paper, in: filed)?.match == .sameBill)
        #expect(DuplicateFinder.find(PaperFacts(hash: "new", reference: "123"), in: filed) == nil)
    }

    @Test func sameSenderAmountAndDate() {
        let paper = PaperFacts(hash: "new", sender: "Helsana", amount: 412.30, date: Day(2026, 3, 1))
        #expect(DuplicateFinder.find(paper, in: filed)?.match == .similar)
        var otherDay = paper
        otherDay.date = Day(2026, 3, 2)
        #expect(DuplicateFinder.find(otherDay, in: filed) == nil)
        #expect(DuplicateFinder.find(PaperFacts(hash: "new", sender: "", amount: 412.30, date: Day(2026, 3, 1)), in: filed) == nil)
    }

    @Test func guessesFromTheFileName() {
        #expect(PaperGuess.kind(fromName: "Rechnung Zahnarzt") == .bill)
        #expect(PaperGuess.kind(fromName: "Lohnabrechnung November") == .payslip)
        #expect(PaperGuess.kind(fromName: "holiday photo") == .other)
        #expect(PaperGuess.date(fromName: "2026-03-04 Dentist") == Day(2026, 3, 4))
        #expect(PaperGuess.date(fromName: "scan_20260304") == Day(2026, 3, 4))
        #expect(PaperGuess.date(fromName: "04.03.2026 Rechnung") == Day(2026, 3, 4))
        #expect(PaperGuess.date(fromName: "Rechnung") == nil)
        #expect(PaperGuess.title(fromName: "2026-03-04 Rechnung_Zahnarzt") == "Rechnung Zahnarzt")
        #expect(PaperGuess.title(fromName: "scan_20260304") == "")
    }
}
