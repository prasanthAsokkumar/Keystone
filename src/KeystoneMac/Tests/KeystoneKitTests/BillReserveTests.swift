import Foundation
import Testing
@testable import KeystoneKit

@Suite("Big bills reserve")
struct BillReserveTests {
    let today = Day(2026, 12, 19)

    /// Pays in on every 1st and takes each bill on its day; returns the lowest balance.
    private func lowest(_ reserve: BillReserve, start: Decimal) -> Decimal {
        var balance = start, low = start
        for offset in 0...370 {
            let day = today.adding(days: offset)
            if offset > 0, day.day == 1 { balance += reserve.monthly }
            balance -= reserve.bills.filter { $0.date == day }.reduce(0) { $0 + $1.amount }
            low = min(low, balance)
        }
        return low
    }

    @Test func coversEveryBillOnItsDay() {
        let reserve = BillReserve([PlannedBill(name: "Tax", amount: 4_800, date: Day(2027, 2, 10)),
                                   PlannedBill(name: "Car", amount: 900, date: Day(2027, 6, 1)),
                                   PlannedBill(name: "Contents", amount: 410, date: Day(2027, 11, 30))], today: today)
        #expect(reserve.total == 6_110)
        #expect(reserve.monthly == 510)
        #expect(reserve.neededToday == 3_780)
        #expect(lowest(reserve, start: reserve.neededToday) == 0)
    }

    @Test func nothingNeededTodayWhenTheBillIsFarOff() {
        let reserve = BillReserve([PlannedBill(name: "Ski pass", amount: 1_200, date: Day(2027, 12, 19))], today: today)
        #expect(reserve.monthly == 100)
        #expect(reserve.neededToday == 0)
    }

    @Test func smallAndLaterBillsStayOutAndOverdueOnesCountInFull() {
        let reserve = BillReserve([PlannedBill(name: "Magazine", amount: 60, date: Day(2027, 3, 1)),
                                   PlannedBill(name: "Later", amount: 500, date: Day(2028, 1, 1)),
                                   PlannedBill(name: "Overdue", amount: 240, date: Day(2026, 12, 1))], today: today)
        #expect(reserve.bills.map(\.name) == ["Overdue"])
        #expect(reserve.neededToday == 240)
    }

    @Test func emptyIsZero() {
        let reserve = BillReserve([], today: today)
        #expect(reserve.monthly == 0 && reserve.neededToday == 0)
    }
}
