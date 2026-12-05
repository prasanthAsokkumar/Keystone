import Foundation
import Testing
@testable import KeystoneKit

@Suite("Notice deadlines")
struct NoticeDeadlineTests {
    @Test func cancelByIsTermEndPlusADayMinusNoticeMinusADay() {
        let next = NoticeDeadline.next(termEnd: Day(2026, 12, 31), renews: true, noticeMonths: 3, today: Day(2026, 6, 1))
        #expect(next?.end == Day(2026, 12, 31) && next?.cancelBy == Day(2026, 9, 30))
        let mid = NoticeDeadline.next(termEnd: Day(2027, 3, 15), renews: false, noticeMonths: 2, today: Day(2026, 6, 1))
        #expect(mid?.cancelBy == Day(2027, 1, 15))
    }

    @Test func basicHealthInsuranceByThe30thOfNovember() {
        let next = NoticeDeadline.next(termEnd: Day(2026, 12, 31), renews: true,
                                       noticeMonths: InsuranceKind.healthBasic.defaultNoticeMonths, today: Day(2026, 11, 1))
        #expect(next?.cancelBy == Day(2026, 11, 30))
    }

    @Test func aRenewingTermRollsOnOnceTheDeadlinePassed() {
        let next = NoticeDeadline.next(termEnd: Day(2026, 12, 31), renews: true, noticeMonths: 3, today: Day(2026, 10, 1))
        #expect(next?.end == Day(2027, 12, 31) && next?.cancelBy == Day(2027, 9, 30))
        #expect(NoticeDeadline.next(termEnd: Day(2026, 12, 31), renews: true, noticeMonths: 3, today: Day(2026, 9, 30))?.end == Day(2026, 12, 31))
    }

    @Test func aTermThatDoesNotRenewEnds() {
        #expect(NoticeDeadline.next(termEnd: Day(2026, 1, 31), renews: false, noticeMonths: 1, today: Day(2026, 2, 1)) == nil)
        #expect(NoticeDeadline.next(termEnd: nil, renews: true, noticeMonths: 3, today: Day(2026, 2, 1)) == nil)
    }

    @Test func premiumsAndCategories() {
        #expect(Premiums.yearly(412.30, every: .monthly) == Decimal(string: "4947.6"))
        #expect(Premiums.yearly(100, every: .quarterly) == 400)
        #expect(InsuranceKind.healthSupplementary.category == "Health insurance")
        #expect(InsuranceKind.car.category == "Other insurance")
    }
}

@Suite("Health costs")
struct HealthCostTests {
    @Test func maximumIsDeductiblePlusCappedShare() {
        #expect(HealthCosts.maximum(deductible: 2_500, isChild: false) == 3_200)
        #expect(HealthCosts.maximum(deductible: 0, isChild: true) == 350)
        #expect(HealthCosts.isChild(birthDate: Day(2019, 5, 1), in: 2026))
        #expect(HealthCosts.isChild(birthDate: Day(2008, 5, 1), in: 2026))
        #expect(!HealthCosts.isChild(birthDate: Day(2007, 5, 1), in: 2026))
    }

    @Test func costSharingBills() {
        #expect(HealthCosts.isCostSharing(title: "Leistungsabrechnung März", sender: "", healthInsurers: []))
        #expect(HealthCosts.isCostSharing(title: "Rechnung", sender: "Helsana Versicherungen AG", healthInsurers: ["Helsana"]))
        #expect(!HealthCosts.isCostSharing(title: "Prämienrechnung", sender: "Helsana", healthInsurers: ["Helsana"]))
        #expect(!HealthCosts.isCostSharing(title: "Rechnung", sender: "IWB", healthInsurers: ["Helsana"]))
    }

    @Test func personSummary() {
        let person = HealthCosts.person(premiums: [412.30, 412.30], costSharing: [480, 120], deductible: 300, isChild: false)
        #expect(person.premiums == Decimal(string: "824.6") && person.costSharing == 600)
        #expect(person.maximum == 1_000 && person.stillPossible == 400)
        #expect(HealthCosts.person(premiums: [], costSharing: [], deductible: nil, isChild: false).stillPossible == nil)
    }
}

@Suite("Your cover")
struct CoverTests {
    let health = SwissCover.items.first { $0.kind == .healthBasic }!
    let contents = SwissCover.items.first { $0.kind == .householdContents }!

    @Test func basicHealthIsPerPerson() {
        let policies: [(kind: InsuranceKind, memberIndex: Int?)] = [(.healthBasic, 0), (.healthBasic, 2)]
        #expect(SwissCover.missing(health, policies: policies, memberCount: 3) == [1])
        #expect(!SwissCover.has(health, policies: policies, memberCount: 3))
        #expect(SwissCover.has(health, policies: policies + [(.healthBasic, 1)], memberCount: 3))
    }

    @Test func aCombinedPolicyCountsForContentsAndLiability() {
        let policies: [(kind: InsuranceKind, memberIndex: Int?)] = [(.householdLiability, nil)]
        #expect(SwissCover.has(contents, policies: policies, memberCount: 3))
        #expect(!SwissCover.has(SwissCover.items.first { $0.kind == .car }!, policies: policies, memberCount: 3))
    }
}
