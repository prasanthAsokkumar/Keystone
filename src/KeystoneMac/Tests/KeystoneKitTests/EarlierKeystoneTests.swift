import Foundation
import Testing
@testable import KeystoneKit

/// The fixture is the earlier app's own database with the made-up Meier family, plus an ended yearly entry, a
/// quarterly income, a changed and a skipped time. Expected figures were computed by the earlier app's C# code
/// (RunwayCalculator, Schedule) for 4 Dec 2026, financial year from April.
@Suite("Earlier Keystone")
struct EarlierKeystoneTests {
    static let today = Day(2026, 12, 4)

    static func fixture() throws -> EarlierKeystone {
        let url = try #require(Bundle.module.url(forResource: "earlier-keystone", withExtension: "db", subdirectory: "Fixtures"))
        return try EarlierKeystone.read(from: url)
    }

    static func close(_ a: Decimal, _ b: String, within: Decimal = Decimal(string: "0.01")!) -> Bool {
        abs((a - Decimal(string: b)!).double) <= within.double
    }

    @Test func readsMembersAccountsEntriesAndChanges() throws {
        let data = try Self.fixture()
        #expect(data.members.map(\.name) == ["Lukas Meier", "Anna Meier", "Sofia Meier"])
        #expect(data.accounts.map(\.kind) == [.current, .savings, .creditCard])
        #expect(data.accounts[2].overdraftLimit == 5000)
        #expect(data.entries.count == 13)
        #expect(data.financialYearStartMonth == 4)
        let salary = try #require(data.entries.first { $0.description == "Salary Lukas" })
        #expect(salary.changes[Day(2026, 11, 25)] == 14_400)
        let groceries = try #require(data.entries.first { $0.description == "Groceries" })
        #expect(groceries.changes[Day(2026, 8, 5)] == .some(nil))
        let transfer = try #require(data.entries.first { $0.kind == .transfer })
        #expect(transfer.accountID == 1 && transfer.toAccountID == 2)
    }

    @Test func readsDebts() throws {
        let data = try Self.fixture()
        let loan = try #require(data.debts.first)
        #expect(data.debts.count == 1)
        #expect(loan.name == "Car loan" && loan.balance == 14_000 && loan.start == Day(2025, 10, 30))
        #expect(loan.yearlyRate == Decimal(string: "3.9") && loan.monthlyPayment == 450)
        #expect(loan.firstPayment == Day(2025, 11, 29) && !loan.interestOnly && loan.payments.isEmpty)
    }

    @Test func leavesTheEarlierDatabaseUnchanged() throws {
        let url = try #require(Bundle.module.url(forResource: "earlier-keystone", withExtension: "db", subdirectory: "Fixtures"))
        let before = try Data(contentsOf: url)
        _ = try EarlierKeystone.read(from: url)
        #expect(try Data(contentsOf: url) == before)
    }

    @Test func missingDatabaseIsNotFound() {
        #expect(throws: EarlierKeystone.Failure.notFound) {
            try EarlierKeystone.read(from: URL(fileURLWithPath: "/tmp/no-such-keystone.db"))
        }
    }

    @Test func runwayMatchesTheEarlierApp() throws {
        let data = try Self.fixture()
        let opening = data.accounts.reduce(Decimal(0)) { $0 + $1.openingBalance }
        let s = Runway.calculate(startingBalance: opening, entries: data.entries, today: Self.today, financialYearStartMonth: 4)
        #expect(s.currentBalance == Decimal(string: "98180.00"))
        #expect(s.runwayMonths == nil && s.zeroCashDate == nil)
        #expect(s.yearStart == Day(2026, 4, 1) && s.yearEnd == Day(2027, 3, 31))
        #expect(s.yearSavedSoFar == Decimal(string: "53780.00"))
        #expect(s.yearExpectedRest == Decimal(string: "26428.03"))
        #expect(s.averagingMonths == 12 && !s.usedPartialMonth)
        #expect(Self.close(s.averageOneTimeExpenses, "94.1666666666"))
        #expect(Self.close(s.livingCostsPerMonth, "5334.1666666666"))
        #expect(abs((s.monthsWithoutIncome ?? 0) - 18.40587408217466) < 0.0001)
        #expect(s.yearAheadIncome == Decimal(string: "136880.00"))
        #expect(Self.close(s.yearAheadExpenses, "64010"))
        #expect(s.status == .healthy)
    }

    @Test func runwayRunsOutOnTheSameDayForTheSameReason() throws {
        let data = try Self.fixture()
        let opening = data.accounts.reduce(Decimal(0)) { $0 + $1.openingBalance }
        let entries = data.entries.filter { $0.description != "Salary Lukas" }
        let s = Runway.calculate(startingBalance: opening, entries: entries, today: Self.today, financialYearStartMonth: 4)
        #expect(s.currentBalance == Decimal(string: "11780.00"))
        #expect(s.zeroCashDate == Day(2027, 10, 1))
        #expect(s.zeroCashCause == "Rent")
        #expect(abs((s.runwayMonths ?? 0) - 9.88911704312115) < 0.0001)
        #expect(s.yearSavedSoFar == Decimal(string: "-11020.00"))
        #expect(s.yearExpectedRest == Decimal(string: "-2371.97"))
        #expect(abs((s.monthsWithoutIncome ?? 0) - 2.2084049367286362) < 0.0001)
        #expect(s.status == .watch)
    }

    @Test func accountBalancesAndThisMonthMatchTheEarlierApp() throws {
        let data = try Self.fixture()
        let main = data.accounts.first?.id
        let balances = data.accounts.map {
            Balances.balance(of: AccountRecord(id: $0.id, openingBalance: $0.openingBalance), entries: data.entries,
                             on: Self.today, mainAccountID: main)
        }
        #expect(balances == [66990, 32080, -890])
        let month = MonthFigures.of(data.entries, today: Self.today)
        #expect(month.income == 11300 && month.spending == 7040 && month.toCome == 8290)
    }
}
