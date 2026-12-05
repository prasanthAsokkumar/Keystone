import Foundation
import Testing
@testable import KeystoneKit

@Suite("Plan for 65")
struct RetirementPlanTests {
    @Test func pillar3aWithdrawalsOneAccountPerYearBefore65() {
        let accounts = (1...3).map { RetirementPlan.Account(name: "3a \($0)", pillar: .pillar3a, balance: 10_000) }
        let person = RetirementPlan.Person(name: "Lukas", birthYear: 1986, accounts: accounts, pillar3aPerYear: 3_000)
        let plan = RetirementPlan.plan(livingCostsPerMonth: 5_000, needPercent: 80, people: [person], thisYear: 2026)
        let withdrawals = plan.people[0].withdrawals
        #expect(withdrawals.map(\.age) == [62, 63, 64])
        #expect(withdrawals.map(\.year) == [2048, 2049, 2050])
        // 25 years of CHF 3'000 split across three accounts.
        #expect(withdrawals.first?.amount == 35_000)
    }

    @Test func neverBefore60() {
        let accounts = (1...7).map { RetirementPlan.Account(name: "3a \($0)", pillar: .pillar3a, balance: 1_000) }
        let plan = RetirementPlan.plan(livingCostsPerMonth: 0, needPercent: 80,
                                       people: [RetirementPlan.Person(name: "Anna", birthYear: 1988, accounts: accounts)], thisYear: 2026)
        #expect(plan.people[0].withdrawals.map(\.age) == [60, 61, 62, 63, 64, 64, 64])
    }

    @Test func theGap() {
        let lukas = RetirementPlan.Person(name: "Lukas", birthYear: 1986, accounts: [
            RetirementPlan.Account(name: "AHV", pillar: .ahv, balance: 0, projectedPension: 24_000),
            RetirementPlan.Account(name: "Fund", pillar: .pensionFund, balance: 90_000, projectedCapital: 300_000),
            RetirementPlan.Account(name: "3a", pillar: .pillar3a, balance: 24_000),
        ])
        let plan = RetirementPlan.plan(livingCostsPerMonth: 6_000, needPercent: 80, people: [lukas], thisYear: 2026)
        #expect(plan.needPerMonth == 4_800)
        // AHV 24'000 + fund 300'000 × 6.8% = 44'400 a year.
        #expect(plan.pensionPerMonth == 3_700)
        #expect(plan.capitalPerMonth == 100)
        #expect(plan.gapPerMonth == 1_000)
        #expect(plan.people[0].retirementYear == 2051)
    }
}
