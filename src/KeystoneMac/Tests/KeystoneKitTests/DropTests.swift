import Testing
@testable import KeystoneKit

struct DropTests {
    let salary = EntryShape(kind: .income, recurrence: .monthly, category: "Salary")
    let groceries = EntryShape(kind: .expense, recurrence: .oneTime, category: "Groceries")
    let rent = EntryShape(kind: .expense, recurrence: .monthly, category: "Rent")

    @Test func expensesTabMakesItAOneTimeExpense() {
        #expect(Drops.entry(rent, onto: .expenses) == EntryShape(kind: .expense, recurrence: .oneTime, category: "Rent"))
        #expect(Drops.entry(groceries, onto: .expenses) == nil)
    }

    @Test func recurringTabMakesItMonthlyAndKeepsAnotherRepeat() {
        #expect(Drops.entry(groceries, onto: .recurring)?.recurrence == .monthly)
        let yearly = EntryShape(kind: .expense, recurrence: .yearly, category: "Other insurance")
        #expect(Drops.entry(yearly, onto: .recurring) == nil)
    }

    @Test func switchingKindDropsTheOtherKindsBuiltInCategory() {
        #expect(Drops.entry(salary, onto: .expenses) == EntryShape(kind: .expense, recurrence: .oneTime, category: "Other"))
        #expect(Drops.entry(groceries, onto: .income) == EntryShape(kind: .income, recurrence: .oneTime, category: "Other"))
        let own = EntryShape(kind: .expense, recurrence: .oneTime, category: "Piano lessons")
        #expect(Drops.entry(own, onto: .income)?.category == "Piano lessons")
    }

    @Test func insuranceAndTaxesSetTheCategory() {
        #expect(Drops.entry(groceries, onto: .insurance)?.category == "Other insurance")
        let health = EntryShape(kind: .expense, recurrence: .monthly, category: "Health insurance")
        #expect(Drops.entry(health, onto: .insurance) == nil)
        #expect(Drops.entry(rent, onto: .taxes) == EntryShape(kind: .expense, recurrence: .monthly, category: "Taxes"))
        #expect(Drops.entry(salary, onto: .taxes)?.kind == .expense)
    }

    @Test func transfersStayTransfers() {
        let transfer = EntryShape(kind: .transfer, recurrence: .monthly, category: "")
        for target in EntryDropTarget.allCases { #expect(Drops.entry(transfer, onto: target) == nil) }
    }

    @Test func aPapersSectionWinsOverTheGuess() {
        #expect(Drops.isInsurance(section: .auto, guessed: true))
        #expect(!Drops.isInsurance(section: .general, guessed: true))
        #expect(!Drops.isInsurance(section: .taxes, guessed: true))
        #expect(Drops.isInsurance(section: .insurance, guessed: false))
        #expect(Drops.isTax(section: .taxes, guessed: false) && !Drops.isTax(section: .insurance, guessed: true))
    }

    @Test func tasksOnlyReorderWithinTheSameDueDay() {
        let day = Day(2026, 12, 8)
        #expect(Drops.canReorderTasks(due: day, onto: day, bothOpen: true))
        #expect(Drops.canReorderTasks(due: nil, onto: nil, bothOpen: true))
        #expect(!Drops.canReorderTasks(due: day, onto: Day(2026, 12, 9), bothOpen: true))
        #expect(!Drops.canReorderTasks(due: day, onto: day, bothOpen: false))
    }
}
