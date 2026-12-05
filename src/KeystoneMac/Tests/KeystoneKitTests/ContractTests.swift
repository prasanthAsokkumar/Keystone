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

@Suite("Important dates")
struct ImportantDateTests {
    @Test func aRepeatingDateMovesOnAfterItPasses() {
        // Winter tyres on 15 October, every 6 months: after that it's 15 April.
        #expect(ImportantDates.next(Day(2026, 10, 15), repeatMonths: 6, today: Day(2026, 12, 5)) == Day(2027, 4, 15))
        #expect(ImportantDates.next(Day(2026, 10, 15), repeatMonths: 6, today: Day(2026, 10, 15)) == Day(2026, 10, 15))
        // From 31 January it stays at month ends rather than drifting.
        #expect(ImportantDates.next(Day(2025, 1, 31), repeatMonths: 12, today: Day(2026, 12, 5)) == Day(2027, 1, 31))
    }

    @Test func aDateThatDoesNotRepeatStays() {
        #expect(ImportantDates.next(Day(2026, 3, 1), repeatMonths: 0, today: Day(2026, 12, 5)) == Day(2026, 3, 1))
    }

    @Test func reminderComesTheLeadTimeBefore() {
        #expect(ImportantDates.remindOn(Day(2027, 5, 1), leadDays: ImportantDateKind.passport.defaultLeadDays) == Day(2027, 1, 31))
        #expect(ImportantDateKind.tyres.defaultRepeatMonths == 6)
    }
}

@Suite("Warranties")
struct WarrantyTests {
    @Test func coveredForTwoYearsByDefault() {
        #expect(WarrantyTerm.until(purchased: Day(2026, 2, 28), months: WarrantyTerm.defaultMonths) == Day(2028, 2, 28))
        #expect(WarrantyTerm.until(purchased: Day(2026, 3, 31), months: 6) == Day(2026, 9, 30))
        #expect(WarrantyTerm.isCovered(purchased: Day(2024, 12, 5), months: 24, today: Day(2026, 12, 5)))
        #expect(!WarrantyTerm.isCovered(purchased: Day(2024, 12, 4), months: 24, today: Day(2026, 12, 5)))
    }
}
