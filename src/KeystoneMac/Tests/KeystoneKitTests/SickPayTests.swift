import Testing
@testable import KeystoneKit

struct SickPayTests {
    @Test func bernScaleFollowsYearsOfService() {
        let start = Day(2020, 3, 1)
        #expect(SickPay.bernScale(started: start, today: Day(2020, 5, 31)) == nil)
        #expect(SickPay.bernScale(started: start, today: Day(2020, 6, 1)) == .weeks(3))
        #expect(SickPay.bernScale(started: start, today: Day(2021, 2, 28)) == .weeks(3))
        #expect(SickPay.bernScale(started: start, today: Day(2021, 3, 1)) == .months(1))
        #expect(SickPay.bernScale(started: start, today: Day(2023, 6, 1)) == .months(2))
        #expect(SickPay.bernScale(started: start, today: Day(2024, 3, 1)) == .months(3))
        #expect(SickPay.bernScale(started: start, today: Day(2029, 3, 1)) == .months(4))
    }
}
