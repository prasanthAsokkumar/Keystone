import Testing
@testable import KeystoneKit

struct TaskTests {
    @Test func repeatsFromTheDueDate() {
        let due = Day(2026, 1, 31)
        #expect(TaskRepeat.weekly.next(after: due) == Day(2026, 2, 7))
        #expect(TaskRepeat.monthly.next(after: due) == Day(2026, 2, 28))
        #expect(TaskRepeat.quarterly.next(after: due) == Day(2026, 4, 30))
        #expect(TaskRepeat.yearly.next(after: Day(2024, 2, 29)) == Day(2025, 2, 28))
        #expect(!TaskRepeat.never.repeats && TaskRepeat.weekly.repeats)
    }

    @Test func overdueAndDueSoon() {
        let today = Day(2026, 12, 5)
        #expect(TaskState(due: Day(2026, 12, 4)).isOverdue(today: today))
        #expect(!TaskState(due: today).isOverdue(today: today))
        #expect(!TaskState(due: Day(2026, 12, 4), completedOn: today).isOverdue(today: today))
        #expect(!TaskState(due: nil).isOverdue(today: today))
        #expect(TaskState(due: Day(2026, 12, 12)).isDue(within: 7, today: today))
        #expect(!TaskState(due: Day(2026, 12, 13)).isDue(within: 7, today: today))
        #expect(TaskState(due: Day(2026, 11, 1)).isDue(within: 7, today: today))
    }
}
