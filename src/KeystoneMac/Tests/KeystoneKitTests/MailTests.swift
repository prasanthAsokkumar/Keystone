import Foundation
import Testing
@testable import KeystoneKit

/// S-068: what a paper in the inbox must show before it counts as ready.
struct MailTests {
    let gym = OpenMatter(id: UUID(), recipient: "Fitnesspark Basel", reference: "FP-20331", about: "Cancellation: Gym", sentOn: Day(2026, 11, 23))
    let insurer = OpenMatter(id: UUID(), recipient: "Mobiliar", reference: "", about: "Cancellation: Car", sentOn: Day(2026, 11, 1))

    @Test(arguments: ["Total CHF 1'286.40", "Total 1 286,40", "1286.40 CHF", "Montant: 1’286.40."])
    func anAmountIsFoundHoweverItIsWritten(text: String) {
        #expect(MailRules.shows(Decimal(string: "1286.40")!, in: text))
    }

    @Test func anotherAmountIsNotTakenForIt() {
        #expect(!MailRules.shows(286.40, in: "Total CHF 1'286.40"))
        #expect(!MailRules.shows(286, in: "Total CHF 286.40"))
        #expect(!MailRules.shows(28, in: "Total CHF 286.00"))
        #expect(MailRules.shows(286, in: "Total CHF 286.–") && MailRules.shows(286, in: "Fr. 286.00") && MailRules.shows(286, in: "Busse: 286"))
    }

    @Test(arguments: ["per 30.06.2027", "am 30. Juni 2027", "au 30 juin 2027", "on June 30, 2027", "30.6.27", "2027-06-30"])
    func aDayIsFoundHoweverItIsWritten(text: String) {
        #expect(MailRules.shows(Day(2027, 6, 30), in: text))
        #expect(!MailRules.shows(Day(2027, 6, 3), in: text))
        #expect(!MailRules.shows(Day(2027, 7, 30), in: text))
    }

    @Test func accentsInMonthsDoNotMatter() {
        #expect(MailRules.shows(Day(2027, 3, 1), in: "ab 1. März 2027") && MailRules.shows(Day(2027, 8, 1), in: "dès le 1er août 2027"))
    }

    @Test func aKnownCompanyIsFoundInTheFirstLines() {
        #expect(MailRules.knownSender(in: "HELSANA Versicherungen AG\nZürich", known: ["Helsana", "AXA", "Helsana Versicherungen"]) == "Helsana Versicherungen")
        #expect(MailRules.knownSender(in: "Taxation office", known: ["AXA", "Axa"]) == nil)
    }

    @Test func aLetterAnswersOnlyCasesOfItsSenderOrNumber() {
        let open = [gym, insurer]
        #expect(MailRules.matters(sender: "Fitnesspark", text: "", date: Day(2026, 12, 3), open: open) == [gym])
        #expect(MailRules.matters(sender: "Migros", text: "Ihr Vertrag FP 20331", date: Day(2026, 12, 3), open: open) == [gym])
        #expect(MailRules.matters(sender: "Helsana", text: "Ihre Prämie", date: Day(2026, 12, 3), open: open).isEmpty)
        #expect(MailRules.matters(sender: "Fitnesspark Basel", text: "", date: Day(2026, 11, 3), open: open).isEmpty, "older than the letter")
    }

    @Test func theNumberSettlesWhichOfTwoCases() {
        var second = gym
        second.id = UUID()
        second.reference = "FP-99999"
        let found = MailRules.matters(sender: "Fitnesspark Basel", text: "Mitglied FP-99999", date: nil, open: [gym, second])
        #expect(found == [second])
        #expect(MailRules.matters(sender: "Fitnesspark Basel", text: "", date: nil, open: [gym, second]).count == 2)
    }

    @Test func aRefusalIsNeverAConfirmation() {
        #expect(MailRules.verdict(text: "Gerne bestätigen wir Ihre Kündigung per 30. Juni 2027.") == .confirmed)
        #expect(MailRules.verdict(text: "Wir können Ihre Kündigung nicht\nbestätigen.") == .refused)
        #expect(MailRules.verdict(text: "Wir bestätigen den Eingang. Eine Kündigung ist nicht möglich.") == .unclear)
        #expect(MailRules.verdict(text: "Nous confirmons la résiliation.") == .confirmed)
        #expect(MailRules.verdict(text: "Danke für Ihr Schreiben.") == .unclear)
        // The model alone can't settle a case against, or without, the letter's words.
        #expect(MailRules.verdict(ai: .confirmed, text: "Leider zu spät eingetroffen.") == .unclear)
        #expect(MailRules.verdict(ai: .confirmed, text: "Danke für Ihr Schreiben.") == .unclear)
        #expect(MailRules.verdict(ai: .refused, text: "Danke für Ihr Schreiben.") == .refused)
        #expect(MailRules.verdict(ai: .confirmed, text: "Wir bestätigen die Kündigung.") == .confirmed)
    }

    @Test func figuresTheTextDoesNotShowAreDoubted() {
        let details = PaperDetails(kind: .bill, title: "Dentist", sender: "Praxis", amount: 340, dueDate: Day(2026, 12, 24))
        let shown = MailReading(text: "Total 340.00, zahlbar bis 24.12.2026", details: details)
        #expect(MailRules.doubts(shown, kind: .bill, amount: 340, dueDate: Day(2026, 12, 24), duplicate: nil).isEmpty)
        let other = MailReading(text: "Total 430.00, zahlbar innert 30 Tagen", details: details)
        #expect(MailRules.doubts(other, kind: .bill, amount: 340, dueDate: Day(2026, 12, 24), duplicate: nil)
                == [.notInPaper(.amount), .notInPaper(.dueDate)])
        #expect(MailRules.doubts(shown, kind: .bill, amount: nil, dueDate: nil, duplicate: "Dentist") == [.duplicate(title: "Dentist"), .noAmount])
        #expect(MailRules.doubts(MailReading(text: "x"), kind: .letter, amount: nil, dueDate: nil, duplicate: nil) == [.notRead])
    }

    @Test func aQrBillNeedsNoProof() {
        let bill = QrBill(iban: "CH4431999123000889012", creditor: "IWB", amount: 120, currency: "CHF", referenceType: "NON",
                          reference: "", message: "", dueDate: Day(2027, 1, 5))
        #expect(MailRules.doubts(MailReading(bill: bill), kind: .bill, amount: 120, dueDate: Day(2027, 1, 5), duplicate: nil).isEmpty)
    }

    @Test func theModelIsAskedAboutWaitingCases() async throws {
        let model = FakeModel(#"{"task":"","task_due":"","matter":2,"verdict":"confirmed","end_date":"30.06.2027"}"#)
        let paper = AIDocument(fileName: "scan.pdf", text: "Kündigungsbestätigung")
        let ask = try await PaperAI.ask(paper, with: model, today: Day(2026, 12, 15), language: "German", matters: [insurer, gym])
        #expect(ask == LetterAsk(matter: gym.id, verdict: .confirmed, endDate: Day(2027, 6, 30)))
        #expect(model.asked?.instructions.contains("2. Cancellation: Gym, letter to Fitnesspark Basel") == true)
        #expect(try PaperAI.parseAsk(#"{"task":"Return the form","matter":7}"#, matters: [gym]) == LetterAsk(task: "Return the form"))
    }

    @Test func anAnswerGivesNoInventedTask() {
        let text = "Wir bestätigen das Ende am 30.06.2027. Bitte senden Sie den Router bis 31.07.2027 zurück."
        let end = Day(2027, 6, 30)
        #expect(MailRules.task(LetterAsk(task: "Confirm it", taskDue: Day(2026, 12, 15), matter: gym.id, endDate: end), text: text) == nil)
        #expect(MailRules.task(LetterAsk(task: "Confirm it", taskDue: end, matter: gym.id, endDate: end), text: text) == nil)
        #expect(MailRules.task(LetterAsk(task: "Return the router", taskDue: Day(2027, 7, 31), matter: gym.id, endDate: end), text: text)?.due == Day(2027, 7, 31))
        #expect(MailRules.task(LetterAsk(task: "Return the form"), text: "")?.title == "Return the form")
    }

    /// Misreadings of the real model (qwen2.5vl:7b) on made-up letters.
    @Test func aRecordMustFitThePaper() {
        func record(_ kind: DocumentKind, _ record: PaperRecord, answer: Bool = false) -> PaperRecord? {
            MailRules.record(PaperDetails(kind: kind, record: record), answersCase: answer)
        }
        let leasing = PaperRecord(kind: .contract, subkind: "leasing", cost: 89, frequency: .monthly, endDate: Day(2027, 6, 30))
        #expect(record(.invoice, leasing) == nil, "a service invoice")
        #expect(record(.notice, leasing, answer: true) == nil && record(.contract, leasing, answer: true) == nil, "a confirmed cancellation")
        #expect(record(.contract, leasing) == leasing)
        #expect(record(.letter, PaperRecord(kind: .date, subkind: "date", endDate: Day(2027, 1, 9))) == nil, "a school letter's deadline")
        #expect(record(.letter, PaperRecord(kind: .date, subkind: "passport", endDate: Day(2036, 1, 9))) != nil)
        #expect(record(.invoice, PaperRecord(kind: .warranty, item: "Dishwasher")) != nil)
    }

    @Test func aSharedTownIsNotASharedCompany() {
        #expect(MailRules.matters(sender: "Velo Basel", text: "Basel", date: nil, open: [gym]).isEmpty)
        #expect(MailRules.matters(sender: "Kantonspolizei Basel-Stadt", text: "", date: nil, open: [gym]).isEmpty)
        #expect(InsurancePapers.names("Zürich Versicherung", insurer: "Zürich") && !InsurancePapers.names("IWB Basel", insurer: "Fitnesspark Basel"))
    }

    @Test func aReadingSurvivesSaving() throws {
        let reading = MailReading(text: "a", details: PaperDetails(kind: .contract, record: PaperRecord(kind: .contract, cost: 45.5)), ask: LetterAsk(task: "b"))
        #expect(try JSONDecoder().decode(MailReading.self, from: JSONEncoder().encode(reading)) == reading)
    }
}

/// Only with KEYSTONE_LIVE_AI=1 and Ollama running: made-up letters read by the real model.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["KEYSTONE_LIVE_AI"] == "1"), .serialized)
struct LiveMailTests {
    let ollama = Ollama(endpoint: URL(string: "http://localhost:11434")!, model: "qwen2.5vl:7b")
    let today = Day(2026, 12, 15)
    let gym = OpenMatter(id: UUID(), recipient: "Fitnesspark Basel", reference: "FP-20331", about: "Cancellation: Fitnessabonnement", sentOn: Day(2026, 11, 23))
    let insurer = OpenMatter(id: UUID(), recipient: "Mobiliar", reference: "", about: "Cancellation: Hausratversicherung", sentOn: Day(2026, 11, 1))

    private func ask(_ text: String, matters: [OpenMatter]) async throws -> LetterAsk {
        let answer = try await PaperAI.ask(AIDocument(fileName: "Scan.pdf", text: text), with: ollama, today: today, language: "German", matters: matters)
        print("LIVE \(answer)")
        return answer
    }

    @Test func aConfirmation() async throws {
        let text = "Fitnesspark Basel\nFrau Anna Meier\nBasel, 3. Dezember 2026\nIhre Kündigung, Mitglied FP-20331\nSehr geehrte Frau Meier\nGerne bestätigen wir Ihre Kündigung. Ihr Abonnement endet am 30. Juni 2027.\nFreundliche Grüsse"
        let answer = try await ask(text, matters: [insurer, gym])
        #expect(answer.matter == gym.id && answer.verdict == .confirmed && answer.endDate == Day(2027, 6, 30) && MailRules.task(answer, text: text) == nil)
    }

    @Test func aRefusal() async throws {
        let text = "Mobiliar\nBasel, 5. Dezember 2026\nIhre Kündigung der Hausratversicherung\nSehr geehrter Herr Meier\nIhre Kündigung ist nicht fristgerecht eingetroffen. Wir können sie leider nicht akzeptieren. Der Vertrag verlängert sich bis 31. März 2028."
        let answer = try await ask(text, matters: [insurer, gym])
        #expect(answer.matter == insurer.id && answer.verdict == .refused && MailRules.task(answer, text: text) == nil)
    }

    @Test func aTask() async throws {
        let text = "Primarschule Gotthelf\nBasel, 8. Dezember 2026\nSkilager 2027\nLiebe Eltern\nIm Februar findet das Skilager statt. Bitte senden Sie den unterschriebenen Anmeldetalon bis am 9. Januar 2027 an die Klassenlehrperson zurück."
        let answer = try await ask(text, matters: [gym])
        #expect(answer.matter == nil && !answer.task.isEmpty && answer.taskDue == Day(2027, 1, 9))
    }

    @Test func anAdvert() async throws {
        let answer = try await ask("Möbel Muster AG\nGrosser Winterverkauf! 30% auf alle Sofas bis 31. Januar 2027. Wir freuen uns auf Ihren Besuch.", matters: [gym])
        #expect(answer.task.isEmpty && answer.matter == nil)
    }
}
