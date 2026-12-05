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
