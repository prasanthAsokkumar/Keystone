import Testing
@testable import KeystoneKit

struct CaseTests {
    let today = Day(2026, 12, 15)

    @Test func stageFollowsTheDates() {
        #expect(CaseStage.of(sentOn: nil, followUpOn: nil, outcome: nil, today: today) == .draft)
        #expect(CaseStage.of(sentOn: today, followUpOn: today.adding(days: 1), outcome: nil, today: today) == .waiting)
        #expect(CaseStage.of(sentOn: today.adding(days: -21), followUpOn: today, outcome: nil, today: today) == .followUp)
        #expect(CaseStage.of(sentOn: today, followUpOn: today, outcome: .accepted, today: today) == .done(.accepted))
    }

    @Test func followUpLeavesTimeForASecondLetter() {
        #expect(CaseDates.followUp(sent: today, arriveBy: nil) == today.adding(days: 21))
        #expect(CaseDates.followUp(sent: today, arriveBy: today.adding(days: 90)) == today.adding(days: 21))
        #expect(CaseDates.followUp(sent: today, arriveBy: today.adding(days: 20)) == today.adding(days: 13))
        // A tight deadline: still a week for them to answer.
        #expect(CaseDates.followUp(sent: today, arriveBy: today.adding(days: 5)) == today.adding(days: 7))
        #expect(CaseDates.followUp(sent: today, arriveBy: today.adding(days: -2)) == today.adding(days: 21))
    }

    @Test func aDraftNeedsAttentionInsideTheNoticeWindow() {
        #expect(CaseDates.draftNeedsAttention(arriveBy: today.adding(days: 60), today: today))
        #expect(!CaseDates.draftNeedsAttention(arriveBy: today.adding(days: 61), today: today))
        #expect(CaseDates.draftNeedsAttention(arriveBy: nil, today: today))
    }

    @Test func cancellationNamesNumberPersonAndEnd() {
        var facts = LetterFacts(kind: .cancelPolicy)
        facts.subject = "Grundversicherung"
        facts.reference = "77.123"
        facts.concerns = "Sofia Meier"
        facts.date = Day(2027, 12, 31)
        facts.signer = "Anna Meier"
        let german = Letters.write(facts, in: .german)
        #expect(german.subject == "Kündigung, Grundversicherung, Nr. 77.123")
        #expect(german.body.contains("für Sofia Meier fristgerecht per 31. Dezember 2027"))
        #expect(german.body.contains("nächstmöglichen Termin"))
        #expect(german.body.hasSuffix("Anna Meier"))
        #expect(!german.body.contains("ß"))
        #expect(Letters.write(facts, in: .french).body.contains("pour le 31 décembre 2027"))
        #expect(Letters.write(facts, in: .english).body.contains("on 31 December 2027"))
    }

    @Test(arguments: CaseKind.allCases, LetterLanguage.allCases)
    func everyLetterReadsCleanly(kind: CaseKind, language: LetterLanguage) {
        // With as little as possible filled in, no letter may show a gap or a leftover.
        var facts = LetterFacts(kind: kind)
        facts.subject = "Test"
        facts.paid = 50
        let body = Letters.write(facts, in: language).body
        for bad in ["  ", "nil", "Optional", " .", " ,"] where !(language == .french && bad == " .") { #expect(!body.contains(bad), "\(bad) in \(body)") }
        #expect(body.components(separatedBy: "\n\n").count >= 4)
    }

    @Test func aLetterIsDatedFromTheTown() {
        #expect(Letters.place(address: "Rheingasse 12\n4058 Basel") == "Basel")
        #expect(Letters.place(address: "Weg 1\nCH-2502 Biel/Bienne\n") == "Biel/Bienne")
        #expect(Letters.place(address: "") == "")
    }

    @Test func aReminderNamesTheFirstLetter() {
        var facts = LetterFacts(kind: .disputeBill)
        facts.firstSent = Day(2026, 11, 2)
        let letter = Letters.write(facts, in: .german)
        #expect(letter.subject.hasPrefix("Erinnerung: "))
        #expect(letter.body.contains("2. November 2026"))
    }

    @Test func aWarrantyClaimAsksForRepairOrMoneyBack() {
        var facts = LetterFacts(kind: .warrantyClaim)
        facts.subject = "Laptop"
        #expect(Letters.write(facts, in: .english).body.contains("repair or replace it free of charge"))
        facts.paid = 120
        #expect(Letters.write(facts, in: .english).body.contains("CHF 120.00"))
    }
}
