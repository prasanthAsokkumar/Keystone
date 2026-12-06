import CoreGraphics
import ImageIO
import Foundation
import Testing
@testable import KeystoneKit

/// Answers with a fixed JSON and remembers what it was asked.
final class FakeModel: AIModel, @unchecked Sendable {
    let reply: String
    var asked: (instructions: String, document: AIDocument, schema: [String: JSONValue])?
    init(_ reply: String) { self.reply = reply }

    func answer(instructions: String, document: AIDocument, request: String, schema: [String: JSONValue]) async throws -> String {
        asked = (instructions, document, schema)
        return reply
    }
}

struct PaperAITests {
    let today = Day(2026, 12, 6)
    let household = ["Lukas Meier", "Anna Meier", "Sofia Meier"]
    let bill = AIDocument(fileName: "iwb.pdf", text: "IWB Basel, Rechnung Strom Q4, Total CHF 286.40, zahlbar bis 3.12.2026, Lukas Meier")

    @Test func aPaperIsDescribedWithItsPerson() async throws {
        let model = FakeModel(#"{"type":"bill","title":"Electricity Q4","sender":"IWB","date":"2026-11-16","amount":"1'286.40","due_date":"03.12.2026","person":"Lukas Meier"}"#)
        let details = try await PaperAI.describe(bill, with: model, today: today, household: household)
        #expect(details == PaperDetails(kind: .bill, title: "Electricity Q4", sender: "IWB", date: Day(2026, 11, 16),
                                        amount: Decimal(string: "1286.4"), dueDate: Day(2026, 12, 3), person: "Lukas Meier"))
        #expect(model.asked?.instructions.contains("Anna Meier") == true)
        #expect(model.asked?.instructions.contains("2026-12-06") == true)
        if case .array(let required)? = model.asked?.schema["required"] { #expect(required.contains("person")) }
    }

    @Test func missingOrOddFieldsStayEmpty() throws {
        let details = try PaperAI.parseDetails(#"{"type":"poster","title":"","sender":"x","date":"31.02.2026","amount":0,"due_date":""}"#)
        #expect(details.kind == nil && details.amount == nil && details.date == nil && details.dueDate == nil)
        #expect(throws: AIError.unreadableAnswer) { try PaperAI.parseDetails("Sure! Here is the JSON") }
    }

    @Test func entriesAreSuggestedWithKnownCategories() async throws {
        let model = FakeModel(#"{"entries":[{"description":"Roche salary","amount":7200,"type":"income","date":"2026-11-25","frequency":"monthly","category":"salary"},{"description":"","amount":5,"type":"expense","date":"","frequency":"once","category":"Other"},{"description":"Gym","amount":-89,"type":"expense","date":"","frequency":"weird","category":"Fitness"}]}"#)
        let entries = try await PaperAI.entries(bill, with: model, today: today)
        #expect(entries == [
            SuggestedEntry(description: "Roche salary", amount: 7200, isIncome: true, date: Day(2026, 11, 25), recurrence: .monthly, category: "Salary"),
            SuggestedEntry(description: "Gym", amount: 89, isIncome: false, date: today, recurrence: .oneTime, category: "Other"),
        ])
    }

    @Test func pensionLettersGiveTheirFigures() async throws {
        let model = FakeModel(#"{"pillar":"pension_fund","provider":"Pensionskasse Basel","date":"2026-01-01","balance":"84'250.00","paid_in":9600,"projected_capital":412000,"projected_pension":28016,"buy_in":0,"person":"Anna"}"#)
        let letter = try await PaperAI.pension(bill, with: model, household: household)
        #expect(letter.pillar == .pensionFund && letter.balance == 84250 && letter.buyIn == nil && letter.person == "Anna")
    }

    @Test func theNameOnAPaperFindsOneMember() {
        #expect(People.match("Lukas Meier", members: household) == 0)
        #expect(People.match("Frau A. Meier-Müller, Anna", members: household) == 1)
        #expect(People.match("sofia", members: household) == 2)
        // The family name alone, two members together, or nobody known: shared.
        #expect(People.match("Familie Meier", members: household) == nil)
        #expect(People.match("Lukas und Anna Meier", members: household) == nil)
        #expect(People.match("Hans Muster", members: household) == nil)
        #expect(People.match("", members: household) == nil)
    }

    @Test func theContextGrowsWithTheText() {
        #expect(AIDocument(fileName: "a", text: "short").contextSize == 4_096)
        #expect(AIDocument(fileName: "a", text: String(repeating: "x", count: 30_000)).contextSize == 32_768)
        #expect(AIDocument(fileName: "a", text: "", image: Data([1])).contextSize == 8_192)
    }

    @Test func textFilesAreReadAsTextAndPhotosAsPictures() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "keystone-ai-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let text = folder.appending(path: "note.txt")
        try Data("Gemeinde Basel, Steuererklärung 2026 bis 31.3.2027".utf8).write(to: text)
        #expect(AIDocument.read(text).text.contains("Steuererklärung") && !AIDocument.read(text).isImage)
        let image = CGContext(data: nil, width: 2000, height: 1000, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        let png = try #require(AIDocument.png(image))
        let photo = folder.appending(path: "scan.png")
        try png.write(to: photo)
        let read = AIDocument.read(photo)
        #expect(read.isImage)
        let source = try #require(CGImageSourceCreateWithData(read.image! as CFData, nil))
        #expect(CGImageSourceCreateImageAtIndex(source, 0, nil)?.width == 1280)
    }

    /// Only with KEYSTONE_LIVE_AI=1 and Ollama running: a made-up Meier bill read by the real model.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KEYSTONE_LIVE_AI"] == "1"))
    func theLocalModelReadsAMadeUpBill() async throws {
        let ollama = Ollama(endpoint: URL(string: "http://localhost:11434")!, model: "qwen2.5vl:7b")
        let paper = AIDocument(fileName: "IWB Rechnung.pdf", text: """
            IWB Industrielle Werke Basel
            Herr Lukas Meier, Musterweg 12, 4051 Basel
            Basel, 16. November 2026
            Rechnung Strom 4. Quartal 2026
            Total zu bezahlen CHF 286.40
            Zahlbar bis 3. Dezember 2026
            """)
        let details = try await PaperAI.describe(paper, with: ollama, today: today, household: household)
        #expect(details.kind?.isPayable == true)
        #expect(details.amount == Decimal(string: "286.4"))
        #expect(details.dueDate == Day(2026, 12, 3))
        #expect(People.match(details.person, members: household) == 0)
    }
}
