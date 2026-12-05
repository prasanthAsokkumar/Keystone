import Testing
@testable import KeystoneKit

@Suite("Contracts and deadlines")
struct ContractTests {
    @Test func sameDeadlineRuleAsInsurance() {
        // A gym contract to 30 June with 2 months' notice: cancel by 30 April.
        let next = NoticeDeadline.next(termEnd: Day(2027, 6, 30), renews: true, noticeMonths: 2, today: Day(2027, 1, 10))
        #expect(next?.cancelBy == Day(2027, 4, 30) && next?.end == Day(2027, 6, 30))
        // Once that has passed, a renewing contract rolls to next year's term.
        let later = NoticeDeadline.next(termEnd: Day(2027, 6, 30), renews: true, noticeMonths: 2, today: Day(2027, 5, 1))
        #expect(later?.end == Day(2028, 6, 30))
    }

    @Test func noEndDateMeansAnyTime() {
        #expect(NoticeDeadline.next(termEnd: nil, renews: true, noticeMonths: 1, today: Day(2027, 1, 10)) == nil)
        #expect(Deadlines.earliestEnd(noticeMonths: 1, today: Day(2027, 1, 31)) == Day(2027, 2, 28))
    }

    @Test func nextYearKeepsTwelveMonthsSoonestFirst() {
        let today = Day(2027, 1, 10)
        let items = [
            DeadlineItem(title: "Gym", detail: "", cancelBy: Day(2027, 4, 30), end: Day(2027, 6, 30)),
            DeadlineItem(title: "Helsana", detail: "", cancelBy: Day(2027, 11, 30), end: Day(2027, 12, 31)),
            DeadlineItem(title: "Rent", detail: "", cancelBy: Day(2028, 3, 31), end: Day(2028, 6, 30)),
            DeadlineItem(title: "Old", detail: "", cancelBy: Day(2027, 1, 9), end: Day(2027, 3, 31)),
        ]
        #expect(Deadlines.nextYear(items, today: today).map(\.title) == ["Gym", "Helsana"])
    }

    @Test func kindsHaveUsualNoticeAndCategory() {
        #expect(ContractKind.rent.defaultNoticeMonths == 3 && ContractKind.rent.category == "Rent")
        #expect(ContractKind.mobile.category == "Subscriptions")
    }
}
