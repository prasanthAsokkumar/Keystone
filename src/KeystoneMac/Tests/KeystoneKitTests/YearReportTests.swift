import Foundation
import Testing
@testable import KeystoneKit

@Suite("Financial year")
struct FinancialYearTests {
    let entries = [
        EntryRecord(id: 1, category: "Salary", amount: 5_000, kind: .income, recurrence: .monthly, date: Day(2026, 1, 25)),
        EntryRecord(id: 2, category: "Rent", amount: 2_000, kind: .expense, recurrence: .monthly, date: Day(2026, 1, 1)),
        EntryRecord(id: 3, category: "", amount: 300, kind: .expense, date: Day(2026, 5, 9)),
        EntryRecord(id: 4, amount: 800, kind: .transfer, recurrence: .monthly, date: Day(2026, 1, 26), toAccountID: 2),
        EntryRecord(id: 5, category: "Debt repayment", amount: 10_000, kind: .income, date: Day(2026, 4, 1), isDebtPayment: true),
    ]

    @Test func anyStartMonth() {
        let year = YearReport.build(entries, startYear: 2026, startMonth: 4, today: Day(2026, 6, 15))
        #expect(year.start == Day(2026, 4, 1) && year.end == Day(2027, 3, 31))
        #expect(year.months.first?.start == Day(2026, 4, 1) && year.months.last?.start == Day(2027, 3, 1))
        #expect(FinancialYear.start(containing: Day(2027, 2, 1), startMonth: 4) == Day(2026, 4, 1))
    }

    @Test func plannedSpendingAfterTodayIsApart() {
        let year = YearReport.build(entries, startYear: 2026, startMonth: 1, today: Day(2026, 6, 15))
        let june = year.months[5]
        #expect(june.expenses == 2_000 && june.planned == 0)
        #expect(year.months[6].expenses == 0 && year.months[6].planned == 2_000)
        #expect(year.planned == 12_000)
        // Transfers and borrowed money are neither earned nor spent.
        #expect(year.income == 60_000 && year.expenses == 24_300 && year.net == 35_700)
    }

    @Test func whereTheMoneyGoes() {
        let year = YearReport.build(entries, startYear: 2026, startMonth: 1, today: Day(2026, 6, 15))
        #expect(year.categories.map(\.name) == ["Rent", YearReport.uncategorized])
        #expect(year.categories.first?.amount == 24_000)
    }

    @Test func csvForSwissExcel() {
        let data = Csv.data(header: ["Date", "Description", "Amount"], rows: [[Csv.date(Day(2026, 1, 5)), "Rent; flat", Csv.amount(1234.5)]])
        #expect(Array(data.prefix(3)) == [0xEF, 0xBB, 0xBF])
        let text = String(decoding: data.dropFirst(3), as: UTF8.self)
        #expect(text == "Date;Description;Amount\r\n2026-01-05;\"Rent; flat\";1234.50\r\n")
        #expect(Csv.amount(-12) == "-12.00")
    }
}
