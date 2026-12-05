import Foundation
import Testing
@testable import KeystoneKit

@Suite("Savings goals")
struct GoalTests {
    let today = Day(2026, 12, 5)

    @Test func monthlyNeededIsWhatIsLeftOverTheMonthsLeft() {
        let goal = GoalProgress(target: 12_000, saved: 3_000, targetDate: Day(2027, 12, 31), today: today)
        #expect(goal.monthsLeft == 12)
        #expect(goal.monthlyNeeded == 750)
        #expect(goal.fraction == 0.25)
    }

    @Test func roundsUpToWholeFrancs() {
        let goal = GoalProgress(target: 1_000, saved: 0, targetDate: Day(2027, 3, 1), today: today)
        #expect(goal.monthsLeft == 3)
        #expect(goal.monthlyNeeded == 334)
    }

    @Test func dueThisMonthCountsAsOneMonth() {
        let goal = GoalProgress(target: 500, saved: 200, targetDate: Day(2026, 12, 20), today: today)
        #expect(goal.monthsLeft == 1 && goal.monthlyNeeded == 300)
    }

    @Test func noDateOrReachedHasNoMonthlyFigure() {
        #expect(GoalProgress(target: 500, saved: 0, targetDate: nil, today: today).monthlyNeeded == nil)
        let reached = GoalProgress(target: 500, saved: 600, targetDate: Day(2027, 6, 1), today: today)
        #expect(reached.isReached && reached.monthlyNeeded == nil && reached.fraction == 1 && reached.left == 0)
    }

    @Test func emergencyFundIsThreeMonthsOfLivingCosts() {
        #expect(GoalProgress.emergencyFund(livingCostsPerMonth: 4_210) == 12_700)
        #expect(GoalProgress.emergencyFund(livingCostsPerMonth: 4_000) == 12_000)
        #expect(GoalProgress.emergencyFund(livingCostsPerMonth: 0) == 0)
    }
}
