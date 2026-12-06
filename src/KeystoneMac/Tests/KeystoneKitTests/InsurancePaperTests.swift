import Foundation
import Testing
@testable import KeystoneKit

struct InsurancePaperTests {
    let today = Day(2026, 12, 6)

    @Test func aTermThatHasntBegunStartsOnItsFirstDay() {
        #expect(InsurancePapers.premiumStart(.monthly, termEnd: Day(2027, 12, 31), today: today) == Day(2027, 1, 1))
    }

    @Test func aRunningTermStartsWithTheNextPayment() {
        #expect(InsurancePapers.premiumStart(.monthly, termEnd: Day(2026, 12, 31), today: today) == Day(2027, 1, 1))
        #expect(InsurancePapers.premiumStart(.quarterly, termEnd: Day(2027, 3, 31), today: today) == Day(2027, 1, 1))
        #expect(InsurancePapers.premiumStart(.yearly, termEnd: Day(2027, 3, 31), today: today) == Day(2027, 4, 1))
    }

    @Test func withoutATermEndItStartsNextMonth() {
        #expect(InsurancePapers.premiumStart(.yearly, termEnd: nil, today: today) == Day(2027, 1, 1))
    }

    @Test func theModelsKindWordsAreKnown() {
        #expect(InsurancePapers.kind("health_basic") == .healthBasic)
        #expect(InsurancePapers.kind("household_liability") == .householdLiability)
        #expect(InsurancePapers.kind("car") == .car)
        #expect(InsurancePapers.kind("spaceship") == nil)
        #expect(InsurancePapers.kind("") == nil)
    }

    @Test func anInsurerIsNamedByItsOwnWords() {
        #expect(InsurancePapers.names("Helsana Zusatzversicherung", insurer: "Helsana Versicherungen AG"))
        #expect(InsurancePapers.names("Prämie AXA Winterthur", insurer: "AXA"))
        #expect(!InsurancePapers.names("Allianz Versicherungen AG", insurer: "Helsana Versicherungen AG"))
        #expect(!InsurancePapers.names("Krankenkasse", insurer: "Krankenkasse"))
    }

    @Test func policyNumbersCompareWithoutPunctuation() {
        #expect(InsurancePapers.sameNumber("12.345.678-9", "123456789"))
        #expect(!InsurancePapers.sameNumber("", ""))
        #expect(!InsurancePapers.sameNumber("1234", "1235"))
    }

    @Test func theRecordPartOfAnAnswerIsRead() throws {
        let details = try PaperAI.parseDetails(#"{"type":"policy","title":"Health insurance 2027","sender":"Helsana","date":"2026-10-01","amount":0,"due_date":"","record":"insurance","record_kind":"health_basic","reference":"80.123.456","cost":412.3,"frequency":"monthly","end_date":"2027-12-31","notice_months":1,"item":""}"#)
        #expect(details.record == PaperRecord(kind: .insurance, subkind: "health_basic", reference: "80.123.456", cost: Decimal(string: "412.3"),
                                              frequency: .monthly, endDate: Day(2027, 12, 31), noticeMonths: 1))
        let none = try PaperAI.parseDetails(#"{"type":"letter","title":"x","sender":"y","date":"","amount":0,"due_date":"","record":"none","record_kind":"","reference":"","cost":0,"frequency":"once","end_date":"","notice_months":99,"item":""}"#)
        #expect(none.record == nil)
    }
}
