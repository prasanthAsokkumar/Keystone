import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import KeystoneKit

struct InboxTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "keystone-inbox-tests-\(UUID().uuidString)")
    var inbox: URL { Inbox.folder(in: root) }

    func write(_ name: String, _ text: String, age: TimeInterval) -> URL {
        try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let url = inbox.appending(path: name)
        try? Data(text.utf8).write(to: url)
        try? FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-age)], ofItemAtPath: url.path)
        return url
    }

    @Test func filesAreOfferedOnceTheyHaveSettled() {
        let now = Date.now
        #expect(Inbox.isReady(name: "scan.pdf", modified: now.addingTimeInterval(-6), now: now))
        #expect(!Inbox.isReady(name: "scan.pdf", modified: now.addingTimeInterval(-2), now: now))
        #expect(!Inbox.isReady(name: ".DS_Store", modified: .distantPast, now: now))
        #expect(!Inbox.isReady(name: "scan.pdf.icloud", modified: .distantPast, now: now))
        #expect(!Inbox.isReady(name: "scan.pdf.download", modified: .distantPast, now: now))
    }

    @Test func readyListsSettledFilesOldestFirst() {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = write("b.pdf", "second scan", age: 60)
        _ = write("a.pdf", "first scan", age: 120)
        _ = write("c.pdf", "still syncing", age: 1)
        #expect(Inbox.ready(in: inbox).map(\.lastPathComponent) == ["a.pdf", "b.pdf"])
    }

    @Test func copiesOfFiledPapersAreSetAsideAndGoToDeleted() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let filer = DocumentFiler(root: root)
        let original = write("bill.pdf", "Novatec AG bill 2026", age: 60)
        let filedPath = try filer.add(original, kind: .bill, title: "Novatec bill", date: Day(2026, 11, 2), person: nil)
        let hash = try #require(DocumentFiler.hash(of: filer.url(filedPath)))
        let again = write("bill copy.pdf", "Novatec AG bill 2026", age: 60)
        let new = write("letter.pdf", "A new letter from the Gemeinde Basel", age: 60)

        let sorted = Inbox.sort([again, new], filedHashes: [hash])
        #expect(sorted.offer == [new])
        #expect(sorted.filedAlready == [again])

        let moved = try #require(Inbox.discard(again, filer: filer))
        #expect(moved.hasPrefix("Deleted/"))
        #expect(filer.exists(moved))
        #expect(!FileManager.default.fileExists(atPath: again.path))
        #expect(FileManager.default.fileExists(atPath: inbox.path))
    }

    @Test func filedFilesLeaveTheInboxButOtherFilesStay() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let scan = write("scan.pdf", "a scan to file", age: 60)
        let elsewhere = root.appending(path: "Desktop-file.pdf")
        try Data("dropped from the desktop".utf8).write(to: elsewhere)
        #expect(Inbox.contains(scan, root: root))
        #expect(!Inbox.contains(elsewhere, root: root))
        Inbox.remove(scan, root: root)
        Inbox.remove(elsewhere, root: root)
        #expect(!FileManager.default.fileExists(atPath: scan.path))
        #expect(FileManager.default.fileExists(atPath: elsewhere.path))
    }

    // MARK: Text recognition

    /// A white picture with black words, like a phone's photo of a letter.
    static func picture(_ words: String) -> CGImage {
        let width = 1600, height = 400
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica" as CFString, 96, nil)
        let text = NSAttributedString(string: words, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0, green: 0, blue: 0, alpha: 1),
        ])
        context.textPosition = CGPoint(x: 60, y: 160)
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
        return context.makeImage()!
    }

    @Test func photosAreReadWithTextRecognition() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appending(path: "photo.png")
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, Self.picture("Rechnung Novatec"), nil)
        #expect(CGImageDestinationFinalize(destination))
        #expect(await DocumentText.read(url).localizedCaseInsensitiveContains("Rechnung"))
    }

    @Test func imageOnlyPdfsAreReadWithTextRecognition() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appending(path: "scan.pdf")
        var box = CGRect(x: 0, y: 0, width: 800, height: 200)
        let pdf = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        pdf.beginPDFPage(nil)
        pdf.draw(Self.picture("Rechnung Novatec"), in: box)
        pdf.endPDFPage()
        pdf.closePDF()
        // A scan has pictures, not words: PDFKit finds no text in it.
        let words = PDFDocument(url: url)?.string ?? ""
        #expect(words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(await DocumentText.read(url).localizedCaseInsensitiveContains("Rechnung"))
    }
}
