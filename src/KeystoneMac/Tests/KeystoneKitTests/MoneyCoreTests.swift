import Foundation
import Testing
@testable import KeystoneKit

@Suite("Days and money")
struct DayAndMoneyTests {
    @Test func monthsKeepTheDayOrClampToMonthEnd() {
        #expect(Day(2026, 1, 31).adding(months: 1) == Day(2026, 2, 28))
        #expect(Day(2028, 1, 31).adding(months: 1) == Day(2028, 2, 29))
        #expect(Day(2026, 1, 31).adding(months: 2) == Day(2026, 3, 31))
        #expect(Day(2026, 11, 15).adding(months: 3) == Day(2027, 2, 15))
        #expect(Day(2026, 3, 1).adding(months: -3) == Day(2025, 12, 1))
    }

    @Test func dayNumbersRoundTrip() {
        let day = Day(2026, 12, 4)
        #expect(Day(dayNumber: day.dayNumber) == day)
        #expect(Day(2027, 1, 1).dayNumber - Day(2026, 12, 31).dayNumber == 1)
        #expect(Day(1970, 1, 1).dayNumber == 0)
        #expect(Day(iso: "2026-02-30") == Day(2026, 2, 28))
    }

    @Test func swissMoneyText() {
        #expect(Money.text(1234) == "CHF 1'234")
        #expect(Money.text(-890) == "−CHF 890")
        #expect(Money.signed(7200) == "+CHF 7'200")
        #expect(Money.text(1_234_567.6) == "CHF 1'234'568")
        #expect(Money.number(1100) == "1'100.00")
    }

    @Test(arguments: [("1'234.50", "1234.5"), ("1234,50", "1234.5"), ("CHF 89", "89"), ("1,234.50", "1234.5"), (" 12 ", "12")])
    func amountsParse(input: String, expected: String) {
        #expect(Money.parse(input) == Decimal(string: expected))
    }

    @Test(arguments: ["", "abc", "12.345", "1.2.3"])
    func nonAmountsDoNotParse(input: String) {
        #expect(Money.parse(input) == nil)
    }

    @Test func ibanCheck() {
        #expect(Iban.isValid("CH93 0076 2011 6238 5295 7"))
        #expect(!Iban.isValid("CH93 0076 2011 6238 5295 8"))
        #expect(!Iban.isValid("hello"))
        #expect(Iban.formatted("ch9300762011623852957") == "CH93 0076 2011 6238 5295 7")
    }

    @Test func categoriesNormaliseAndSuggest() {
        #expect(Categories.normalize("  groceries ") == "Groceries")
        #expect(Categories.normalize("Bike repairs") == "Bike repairs")
        let suggestions = Categories.suggestions(for: .income, used: ["Bonus", "salary"])
        #expect(suggestions.first == "Salary")
        #expect(suggestions.contains("Bonus"))
        #expect(suggestions.filter { $0.lowercased() == "salary" }.count == 1)
    }
}

@Suite("Recurring entries")
struct ScheduleTests {
    @Test func monthlyFromThe31stLandsOnMonthEnds() {
        let rent = EntryRecord(id: 1, amount: 100, kind: .expense, recurrence: .monthly, date: Day(2026, 1, 31))
        let dates = Schedule.regularDates(rent, from: Day(2026, 1, 1), to: Day(2026, 4, 30))
        #expect(dates == [Day(2026, 1, 31), Day(2026, 2, 28), Day(2026, 3, 31), Day(2026, 4, 30)])
    }

    @Test func quarterlyAndYearlyStopAtTheEndDate() {
        let tax = EntryRecord(id: 1, amount: 1800, kind: .expense, recurrence: .quarterly, date: Day(2026, 3, 31))
        #expect(Schedule.regularDates(tax, from: Day(2026, 1, 1), to: Day(2026, 12, 31)).count == 4)
        let insurance = EntryRecord(id: 2, amount: 1500, kind: .expense, recurrence: .yearly, date: Day(2024, 3, 31),
                                    endDate: Day(2026, 6, 30))
        #expect(Schedule.regularDates(insurance, from: Day(2020, 1, 1), to: Day(2030, 1, 1))
                == [Day(2024, 3, 31), Day(2025, 3, 31), Day(2026, 3, 31)])
    }

    @Test func changedTimesCarryTheirAmountAndSkippedOnesVanish() {
        let salary = EntryRecord(id: 1, amount: 7200, kind: .income, recurrence: .monthly, date: Day(2026, 1, 25),
                                 changes: [Day(2026, 11, 25): Decimal(14_400), Day(2026, 10, 25): Decimal?.none])
        let times: [Occurrence] = Schedule.expand([salary], from: Day(2026, 9, 1), to: Day(2026, 12, 31))
        let dates: [Day] = times.map { $0.date }
        #expect(dates == [Day(2026, 9, 25), Day(2026, 11, 25), Day(2026, 12, 25)])
        let total: Decimal = times.reduce(Decimal(0)) { $0 + $1.amount }
        #expect(total == Decimal(28_800))
    }

    @Test func transfersMoveMoneyButNotCash() {
        let transfer = EntryRecord(id: 1, amount: 800, kind: .transfer, date: Day(2026, 1, 26), accountID: 1, toAccountID: 2)
        let time = Schedule.expand([transfer], from: Day(2026, 1, 1), to: Day(2026, 12, 31))[0]
        #expect(time.signedAmount == 0)
        #expect(Balances.effect(of: time, on: 1, mainAccountID: 1) == -800)
        #expect(Balances.effect(of: time, on: 2, mainAccountID: 1) == 800)
    }
}

@Suite("Accounts")
struct AccountTests {
    let entries = [
        EntryRecord(id: 1, amount: 1000, kind: .income, date: Day(2026, 1, 10)),
        EntryRecord(id: 2, amount: 300, kind: .expense, date: Day(2026, 1, 12), accountID: 2),
        EntryRecord(id: 3, amount: 50, kind: .expense, date: Day(2026, 2, 1)),
    ]

    @Test func entriesWithoutAnAccountBelongToTheFirst() {
        let main = AccountRecord(id: 1, openingBalance: 500)
        #expect(Balances.balance(of: main, entries: entries, on: Day(2026, 1, 31), mainAccountID: 1) == 1500)
        #expect(Balances.balance(of: main, entries: entries, on: Day(2026, 2, 1), mainAccountID: 1) == 1450)
    }

    @Test func matchingTheBankBalanceMovesOnlyTheOpeningBalance() {
        let card = AccountRecord(id: 2, openingBalance: 0)
        let opening = Balances.openingBalance(matching: -250, for: card, entries: entries, on: Day(2026, 2, 1), mainAccountID: 1)
        #expect(opening == 50)
        let matched = AccountRecord(id: 2, openingBalance: opening)
        #expect(Balances.balance(of: matched, entries: entries, on: Day(2026, 2, 1), mainAccountID: 1) == -250)
    }
}
