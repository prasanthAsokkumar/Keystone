import Foundation

/// What the household will need at 65 against the pensions and savings it can count on (S-029). A port of the
/// earlier RetirementPlanner. Savings are spread over 20 years with no interest or inflation, so it errs on the
/// safe side.
public enum RetirementPlan {
    /// Years the savings are assumed to last, from 65 to 85.
    public static let capitalYears = 20

    /// One pension account's latest letter.
    public struct Account: Sendable {
        public let name: String
        public let pillar: PensionPillar
        public let balance: Decimal
        /// A year, from 65.
        public let projectedPension: Decimal?
        public let projectedCapital: Decimal?

        public init(name: String, pillar: PensionPillar, balance: Decimal, projectedPension: Decimal? = nil, projectedCapital: Decimal? = nil) {
            self.name = name
            self.pillar = pillar
            self.balance = balance
            self.projectedPension = projectedPension
            self.projectedCapital = projectedCapital
        }
    }

    public struct Person: Sendable {
        public let name: String
        public let birthYear: Int?
        public let accounts: [Account]
        /// What goes into 3a each year now, continued until 65.
        public let pillar3aPerYear: Decimal

        public init(name: String, birthYear: Int?, accounts: [Account], pillar3aPerYear: Decimal = 0) {
            self.name = name
            self.birthYear = birthYear
            self.accounts = accounts
            self.pillar3aPerYear = pillar3aPerYear
        }
    }

    /// When to take out one 3a account: one account per year keeps each withdrawal's tax lower.
    public struct Withdrawal: Sendable, Equatable {
        public let account: String
        public let year: Int
        public let age: Int
        public let amount: Decimal
    }

    public struct PersonResult: Sendable {
        public let name: String
        /// The year they turn 65; nil without a birth year.
        public let retirementYear: Int?
        public let pensionPerMonth: Decimal
        public let capitalAtRetirement: Decimal
        public let withdrawals: [Withdrawal]
    }

    public struct Result: Sendable {
        public let needPerMonth: Decimal
        public let pensionPerMonth: Decimal
        public let capitalPerMonth: Decimal
        public let people: [PersonResult]

        public var incomePerMonth: Decimal { pensionPerMonth + capitalPerMonth }
        /// What is missing each month; zero when covered.
        public var gapPerMonth: Decimal { max(0, needPerMonth - incomePerMonth) }
        public var coveredShare: Double { needPerMonth <= 0 ? 1 : min(1, (incomePerMonth / needPerMonth).double) }
    }

    public static func plan(livingCostsPerMonth: Decimal, needPercent: Int, people: [Person], thisYear: Int) -> Result {
        let results = people.filter { !$0.accounts.isEmpty }.map { person -> PersonResult in
            let retirementYear = person.birthYear.map { $0 + SwissPension.retirementAge }
            let yearsLeft = retirementYear.map { max(0, $0 - thisYear) } ?? 0
            let pensionPerYear = person.accounts.filter { $0.pillar == .ahv || $0.pillar == .pensionFund }.reduce(Decimal(0)) { sum, account in
                sum + (account.projectedPension ?? (account.projectedCapital.map { $0 * SwissPension.minimumConversionRate } ?? 0))
            }
            let capitalNow = person.accounts.filter { $0.pillar == .pillar3a || $0.pillar == .pillar3b || $0.pillar == .vestedBenefits }
                .reduce(Decimal(0)) { $0 + $1.balance }
            let toCome = person.pillar3aPerYear * Decimal(yearsLeft)
            let pillar3a = person.accounts.filter { $0.pillar == .pillar3a }
            var withdrawals: [Withdrawal] = []
            if let year = retirementYear, !pillar3a.isEmpty {
                // The payments to come are split across the accounts.
                let share = toCome / Decimal(pillar3a.count)
                // The years before 65, so no 3a withdrawal falls in the year the pension fund pays out; never before 60.
                let lastAge = SwissPension.retirementAge - 1
                let firstAge = max(SwissPension.pillar3aEarliestWithdrawalAge, lastAge - pillar3a.count + 1)
                for (index, account) in pillar3a.enumerated() {
                    let age = min(lastAge, firstAge + index)
                    withdrawals.append(Withdrawal(account: account.name, year: year - SwissPension.retirementAge + age, age: age,
                                                  amount: account.balance + share))
                }
            }
            return PersonResult(name: person.name, retirementYear: retirementYear, pensionPerMonth: rounded(pensionPerYear / 12),
                                capitalAtRetirement: capitalNow + toCome, withdrawals: withdrawals)
        }
        let capital = results.reduce(Decimal(0)) { $0 + $1.capitalAtRetirement }
        return Result(needPerMonth: rounded(livingCostsPerMonth * Decimal(needPercent) / 100),
                      pensionPerMonth: results.reduce(0) { $0 + $1.pensionPerMonth },
                      capitalPerMonth: rounded(capital / Decimal(capitalYears * 12)),
                      people: results)
    }

    static func rounded(_ value: Decimal) -> Decimal {
        var value = value, result = Decimal()
        NSDecimalRound(&result, &value, 2, .plain)
        return result
    }
}
