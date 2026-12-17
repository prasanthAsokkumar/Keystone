import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import KeystoneKit

@Suite("Retention and topics")
struct RetentionTests {
    @Test func keepingTimes() {
        #expect(RetentionGuide.keepUntil(kind: .bill, date: Day(2020, 3, 1), paidOn: Day(2020, 4, 1), isOpenBill: false) == Day(2025, 12, 31))
        #expect(RetentionGuide.keepUntil(kind: .bill, date: Day(2020, 3, 1), paidOn: nil, isOpenBill: true) == nil)
        #expect(RetentionGuide.keepUntil(kind: .notice, date: Day(2015, 6, 1), paidOn: nil, isOpenBill: false) == Day(2025, 12, 31))
        #expect(RetentionGuide.keepUntil(kind: .letter, date: Day(2023, 6, 1), paidOn: nil, isOpenBill: false) == Day(2025, 12, 31))
        for kept in [DocumentKind.payslip, .contract, .policy] {
            #expect(RetentionGuide.keepUntil(kind: kept, date: Day(2000, 1, 1), paidOn: nil, isOpenBill: false) == nil)
        }
        #expect(RetentionGuide.canBeThrownAway(kind: .letter, date: Day(2023, 6, 1), paidOn: nil, isOpenBill: false, today: Day(2026, 1, 1)))
        #expect(!RetentionGuide.canBeThrownAway(kind: .letter, date: Day(2023, 6, 1), paidOn: nil, isOpenBill: false, today: Day(2025, 12, 31)))
    }

    @Test func topics() {
        #expect(PaperTopic.isInsurance(kind: .bill, title: "Prämienrechnung", sender: "Some AG"))
        #expect(PaperTopic.isInsurance(kind: .letter, title: "Brief", sender: "Helsana Versicherungen AG"))
        #expect(!PaperTopic.isInsurance(kind: .letter, title: "Brief", sender: "Paxton Ltd"))
        #expect(PaperTopic.isInsurance(kind: .policy, title: "", sender: ""))
        #expect(PaperTopic.isTax(title: "Steuerrechnung 2025", sender: ""))
        #expect(!PaperTopic.isTax(title: "Electricity", sender: "IWB"))
    }

    @Test func searchNeedsEveryWordAndIgnoresAccents() {
        #expect(DocumentSearch.matches("zahnarzt basel", in: ["Dentist", "Zahnarztpraxis Basel"]))
        #expect(DocumentSearch.matches("gebuhr", in: ["Gebühr"]))
        #expect(!DocumentSearch.matches("zahnarzt zürich", in: ["Zahnarztpraxis Basel"]))
        #expect(DocumentSearch.matches("  ", in: []))
    }
}

@Suite("Reading text from files")
struct DocumentTextTests {
    private func folder() -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "keystone-text-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func draw(_ text: String, in context: CGContext, height: CGFloat) {
        let font = CTFontCreateWithName("Helvetica" as CFString, 40, nil)
        let attributed = NSAttributedString(string: text, attributes: [kCTFontAttributeName as NSAttributedString.Key: font])
        context.textPosition = CGPoint(x: 60, y: height - 120)
        CTLineDraw(CTLineCreateWithAttributedString(attributed), context)
    }

    @Test func findsWordsInsideAPdf() async throws {
        let url = folder().appending(path: "letter.pdf")
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        draw("Kündigung Fitnessabo Basel", in: context, height: 842)
        context.endPDFPage()
        context.closePDF()
        let text = await DocumentText.read(url)
        #expect(DocumentSearch.matches("fitnessabo", in: [text]), "read: \(text)")
    }

    @Test func recognisesWordsInAScan() async throws {
        let url = folder().appending(path: "scan.png")
        let (width, height) = (1400, 400)
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        draw("Rechnung Velowerkstatt", in: context, height: CGFloat(height))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        let text = await DocumentText.read(url)
        #expect(DocumentSearch.matches("velowerkstatt", in: [text]), "read: \(text)")
    }
}
