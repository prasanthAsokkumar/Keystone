import Foundation
import SwiftData
import KeystoneKit

/// M8's checks: the big bills reserve (S-079), medical bills to claim back (S-080), what the household may be
/// entitled to (S-081), hidden debt names (S-082), retiring early (S-083), the payoff plan (S-084) and the
/// cheapest deductible (S-085), the spending pie (S-086) and the shopping list (S-087).
extension SelfTest {
    static func runM8(_ model: AppModel) async {
        reserve(model, today: .today)
        claims(model, today: .today)
        entitlements(model, today: .today)
        debtNames(model, today: .today)
        retireEarly(model, today: .today)
        payoff(model, today: .today)
        deductibles(model, today: .today)
        spending(model, today: .today)
        shopping(model, today: .today)
        model.notice = nil
        model.undoManager?.removeAllActions()
        model.save()
    }

    private static func retireEarly(_ model: AppModel, today: Day) {
        let before = model.earlyRetirement()
        let records = model.ledger().records
        check("S-083 counts cash, investments and pensions, not the car", before.plan.total == before.history.last?.total
              && before.plan.total > 0 && before.plan.total < model.ledger().cashToday + model.retirementSavings() + model.assetsWorth(on: today),
              "\(before.plan.total)")
        func adding(_ things: [any PersistentModel]) -> EarlyRetirementPage {
            things.forEach { model.context.insert($0) }
            model.save()
            defer { things.forEach { model.context.delete($0) }; model.save() }
            return model.earlyRetirement()
        }
        let rent = adding([Entry(summary: "Selftest rent", amount: 300, kind: .expense, recurrence: .monthly, date: today.adding(days: 1))])
        check("S-083 more spending raises what is needed and lowers the saving", rent.input.spendingPerMonth > before.input.spendingPerMonth
              && rent.input.freePerMonth == before.input.freePerMonth - 300, "\(before.input.freePerMonth) → \(rent.input.freePerMonth)")
        let paying = Entry(summary: "Selftest 3a", amount: 300, kind: .expense, recurrence: .monthly, date: today.adding(days: 1))
        paying.category = SwissPension.pillar3aCategory
        let saved = adding([paying])
        check("S-083 paying into 3a isn't spending", saved.input.spendingPerMonth == before.input.spendingPerMonth && saved.spendingNow == before.spendingNow)
        let counts = model.settings.earlyCountsAHV
        model.settings.earlyCountsAHV = false
        let withoutAHV = model.earlyRetirement()
        let person = Member(name: "Selftest earner", birthDate: today.adding(years: -50))
        let ahv = PensionAccount(name: "Selftest AHV", pillar: .ahv)
        let letter = PensionStatement(date: today, balance: 0)
        letter.projectedPension = 12_000
        model.context.insert(person)
        model.context.insert(ahv)
        model.context.insert(letter)
        ahv.member = person
        letter.account = ahv
        model.save()
        let ignored = model.earlyRetirement().plan.points.last?.needed ?? 0
        model.settings.earlyCountsAHV = true
        let counted = model.earlyRetirement().plan.points.last?.needed ?? 0
        model.settings.earlyCountsAHV = false
        check("S-083 AHV lowers what is needed, unless it is left out", ignored == withoutAHV.plan.points.last?.needed && counted < ignored,
              "\(ignored) → \(counted)")
        model.context.delete(ahv)
        model.context.delete(person)
        model.save()
        let share = model.settings.earlySpendPercent
        model.settings.earlySpendPercent = 50
        check("S-083 half the spending needs half the savings", abs(model.earlyRetirement().plan.target * 2 - withoutAHV.plan.target) < 10)
        model.settings.earlySpendPercent = share
        model.settings.earlyCountsAHV = counts
        let debt = Debt(name: "Selftest mortgage", balance: 400_000, start: today)
        debt.repayment = .interestOnly
        let owing = adding([debt])
        check("S-083 a debt lowers what is there", owing.plan.total == before.plan.total - 400_000, "\(owing.plan.total)")
        let debt2 = Debt(name: "Selftest mortgage", balance: 400_000, start: today)
        debt2.repayment = .interestOnly
        let home = Asset(name: "Selftest home", kind: .property)
        model.context.insert(home)
        model.record(600_000, on: today, for: home)
        debt2.yearlyRate = 3
        debt2.firstPayment = today.adding(months: 1)
        let owner = adding([debt2, home])
        check("S-083 a home covers its mortgage, but not other debts, and isn't savings itself", owner.plan.total == before.plan.total,
              "\(before.plan.total) → \(owner.plan.total)")
        check("S-083 the mortgage interest goes on after stopping", abs(owner.spendingNow - before.spendingNow - 1_000) < 1,
              "\(before.spendingNow) → \(owner.spendingNow)")
        model.earlyTrial = .init(spendLess: 500)
        check("S-083 trying a change leaves the entries alone", model.ledger().records == records)
        model.earlyTrial = .init()
    }

    private static func reserve(_ model: AppModel, today: Day) {
        let savedAccount = model.settings.reserveAccount, savedTransfer = model.settings.reserveTransfer
        model.settings.reserveAccount = ""
        model.settings.reserveTransfer = ""
        let before = model.billReserve().plan
        let yearly = Entry(summary: "Selftest yearly", amount: 1_200, kind: .expense, recurrence: .yearly, date: today.adding(months: -2))
        let monthly = Entry(summary: "Selftest monthly", amount: 500, kind: .expense, recurrence: .monthly, date: today.adding(months: -2))
        let pot = Account(name: "Selftest pot", kind: .savings, order: 98)
        let bill = Document(title: "Selftest open bill", kind: .bill, date: today)
        bill.amount = 600
        bill.dueDate = today.adding(days: 20)
        model.context.insert(yearly)
        model.context.insert(monthly)
        model.context.insert(pot)
        model.context.insert(bill)
        model.save()
        let plan = model.billReserve().plan
        check("S-079 yearly expenses and open bills count, monthly ones don't", plan.total == before.total + 1_800
              && plan.bills.contains { $0.name == "Selftest yearly" && $0.date == today.adding(months: 10) })
        model.markPaid([bill])
        check("S-079 a paid bill is no longer reserved for", model.billReserve().plan.total == before.total + 1_200)

        model.planReserve(into: pot)
        let first = model.billReserve()
        check("S-079 one click plans the transfer from next month", first.transfer?.amount == first.plan.monthly
              && first.transfer?.date == today.monthStart.adding(months: 1) && first.account === pot && first.isUpToDate)
        yearly.amount = 6_000
        model.save()
        check("S-079 it says when the bills have changed", !model.billReserve().isUpToDate)
        model.planReserve(into: pot)
        let second = model.billReserve()
        let transfers = model.fetch(Entry.self).filter { $0.kind == .transfer && $0.toAccount === pot }
        let next = today.monthStart.adding(months: 1)
        check("S-079 changing it leaves one transfer running", second.isUpToDate && transfers.count == 2
              && transfers.reduce(0) { $0 + $1.total(from: next, to: next.adding(days: 27)) } == second.plan.monthly)

        transfers.forEach(model.context.delete)
        [yearly, monthly].forEach(model.context.delete)
        model.context.delete(bill)
        model.context.delete(pot)
        model.settings.reserveAccount = savedAccount
        model.settings.reserveTransfer = savedTransfer
        model.save()
    }

    private static func claims(_ model: AppModel, today: Day) {
        func add(_ title: String, daysAgo: Int) -> Document {
            let bill = Document(title: title, kind: .bill, date: today.adding(days: -daysAgo))
            bill.amount = 240
            bill.paidOn = today
            model.context.insert(bill)
            return bill
        }
        let before = model.claims(today: today).map(\.document)
        let doctor = add("Selftest Arztpraxis", daysAgo: 40), vet = add("Selftest Tierarzt", daysAgo: 40)
        let old = add("Selftest Spital", daysAgo: 6 * 366)
        model.save()
        let found = model.claims(today: today).map(\.document)
        check("S-080 a doctor's bill is found, the vet's and one past 5 years aren't",
              found.count == before.count + 1 && found.contains { $0 === doctor })
        func inAttention() -> Bool { model.needsAttention(today: today).contains { $0.target == .claims } }
        check("S-080 a bill not sent for a month needs attention", inAttention())
        model.markClaimSent(doctor)
        check("S-080 Mark as Sent keeps the day", doctor.claimSentOn == today && model.claimStage(doctor) == .waiting(since: today))
        let paidBefore = model.claimsPaidBack(in: today.year)
        model.finishClaim(doctor, paidBack: 190)
        check("S-080 what was paid back counts, and the bill is done",
              model.claimsPaidBack(in: today.year) == paidBefore + 190 && model.claimStage(doctor) == .done
              && !model.claims(today: today).contains { $0.document === doctor })
        model.reopenClaim(doctor)
        check("S-080 a claim can be opened again", model.claimStage(doctor) == .toSend && model.claimsPaidBack(in: today.year) == paidBefore)
        model.trackClaim(vet)
        check("S-080 any bill can be claimed by hand", model.claims(today: today).contains { $0.document === vet })
        model.nothingToClaim(model.claims(today: today).map(\.document))
        check("S-080 all can be put aside at once", model.claims(today: today).isEmpty && !inAttention())
        model.reopenClaims(before)
        [doctor, vet, old].forEach(model.context.delete)
        model.save()
    }

    private static func entitlements(_ model: AppModel, today: Day) {
        let saved = model.settings.entitlements
        model.settings.entitlements = []
        let baby = Member(name: "Selftest Baby", birthDate: today.adding(days: -30))
        model.context.insert(baby)
        model.save()
        let open = model.openEntitlements(today: today)
        check("S-081 a birth brings up parental leave and allowances, with the child's name",
              open.contains { $0.item == .parentLeave } && open.contains { $0.item == .familyAllowance && $0.detail.contains("Selftest Baby") })
        check("S-081 every item has an official page", Entitlement.allCases.allSatisfy { $0.page?.scheme == "https" })
        model.markChecked(.premiumReduction, today: today)
        check("S-081 Checked takes it away until next year", !model.openEntitlements(today: today).contains { $0.item == .premiumReduction }
              && model.openEntitlements(today: today.adding(months: 12)).contains { $0.item == .premiumReduction })
        model.doesNotApply(.careCredits)
        check("S-081 Doesn't Apply takes it away for good", !model.openEntitlements(today: today.adding(months: 120)).contains { $0.item == .careCredits })
        model.bringBackEntitlements()
        check("S-081 all can be shown again", model.openEntitlements(today: today).count == open.count)
        model.context.delete(baby)
        model.settings.entitlements = saved
        model.save()
    }

    private static func debtNames(_ model: AppModel, today: Day) {
        let saved = model.settings.showsDebtNames
        check("S-082 names are hidden until switched on", HouseholdSettings().hidesDebtNames)
        model.settings.showsDebtNames = true
        let debt = Debt(name: "Selftest Lender", balance: 900, start: today.adding(days: -1))
        debt.monthlyPayment = 300
        debt.firstPayment = today.adding(days: 2)
        debt.yearlyRate = 5
        debt.notes = "Selftest Lender's address"
        model.context.insert(debt)
        model.save()
        /// Everything on screen or in an export that could say who the debt is with.
        func texts() -> [String] {
            let tax = model.taxYearReport(today.year)
            return model.comingUp(today: today).map(\.title) + model.ledger(today: today).records.map(\.description)
                + model.searchItems().flatMap { [$0.title, $0.detail] + $0.fields }
                + (tax.deductions.lines + tax.assets.lines).flatMap { [$0.label, $0.detail] }
                + [String(decoding: model.yearCSV(), as: UTF8.self), model.shownName(of: debt)]
        }
        func namesIt() -> Bool { texts().contains { $0.contains("Selftest Lender") } }
        let owed = model.ledger(today: today).summary.zeroCashDate
        check("S-082 the name shows until it is hidden", namesIt())
        model.toggleDebtNames()
        check("S-082 hidden, the name is in no list, search, tax line or export", !namesIt())
        check("S-082 the figures stay the same", model.ledger(today: today).summary.zeroCashDate == owed)
        let hidden = model.shownName(of: debt)
        debt.order = -1
        check("S-082 a debt keeps its number when the list is moved", model.shownName(of: debt) == hidden)
        model.edit(debt)
        check("S-082 its form still has the real name", model.debtForm?.name == "Selftest Lender")
        model.closeForms()
        model.toggleDebtNames()
        check("S-082 the name comes back", model.shownName(of: debt) == "Selftest Lender")
        model.context.delete(debt)
        model.settings.showsDebtNames = saved
        model.save()
    }

    private static func payoff(_ model: AppModel, today: Day) {
        let saved = (model.settings.payoffExtra, model.settings.payoffOnce, model.settings.payoffSkipsLong)
        model.settings.payoffExtra = 0
        model.settings.payoffOnce = 0
        model.settings.payoffSkipsLong = false
        func add(_ name: String, _ balance: Decimal, rate: Decimal, _ payment: Decimal) -> Debt {
            let debt = Debt(name: name, balance: balance, start: today)
            debt.yearlyRate = rate
            debt.monthlyPayment = payment
            debt.firstPayment = today.adding(months: 1)
            model.context.insert(debt)
            return debt
        }
        let card = add("Selftest card", 6_000, rate: 11, 150), car = add("Selftest car", 3_000, rate: 3, 100)
        let home = add("Selftest home", 300_000, rate: 1.5, 0)
        home.repayment = .interestOnly
        model.save()
        let plain = model.payoffPlan(for: [card, car], today: today)
        check("S-084 as planned, the date is the one on the debts' own cards",
              plain?.comparison.asPlanned.freeOn == [card, car].compactMap(\.plan.payoffDate).max())
        model.settings.payoffExtra = 400
        let plan = model.payoffPlan(for: [card, car], today: today)
        check("S-084 extra money ends it sooner, the dearest debt first", plan?.isWorthwhile == true && plan?.comparison.suggested.method == .highestInterest
              && (plan?.comparison.suggested.freeOn).map { new in plain?.comparison.asPlanned.freeOn.map { new < $0 } ?? false } == true)
        check("S-084 without an end only while the mortgage counts", model.payoffPlan(for: [card, home], today: today)?.comparison.asPlanned.freeOn == nil)
        model.settings.payoffSkipsLong = true
        let without = model.payoffPlan(for: [card, home], today: today)
        check("S-084 a mortgage can be left out", without?.debts.count == 1 && without?.canSkipLong == true && without?.comparison.asPlanned.freeOn != nil)
        check("S-084 nothing in the plan changes a debt", card.payments.isEmpty && car.payments.isEmpty)
        card.balance = 0
        check("S-084 no plan once nothing is owed", model.payoffPlan(for: [card], today: today) == nil)
        [card, car, home].forEach(model.context.delete)
        (model.settings.payoffExtra, model.settings.payoffOnce, model.settings.payoffSkipsLong) = saved
        model.save()
    }

    private static func deductibles(_ model: AppModel, today: Day) {
        let checked = model.settings.deductiblesChecked
        model.settings.deductiblesChecked = 0
        let person = Member(name: "Selftest Person", birthDate: today.adding(years: -40))
        let policy = InsurancePolicy(insurer: "Selftest Kasse", kind: .healthBasic)
        model.context.insert(person)
        model.context.insert(policy)
        policy.member = person
        policy.premium = 400
        policy.premiumRecurrence = .monthly
        policy.deductible = 2_500
        model.save()
        func line(_ day: Day) -> DeductibleLine? { model.deductibleLines(today: day).first { $0.policy === policy } }
        check("S-085 nothing is suggested without medical costs", line(today)?.check == nil && line(today)?.recorded.isEmpty == true)

        func add(_ title: String, _ amount: Decimal, _ day: Day) -> Document {
            let paper = Document(title: title, kind: .bill, date: day)
            paper.amount = amount
            paper.member = person
            model.context.insert(paper)
            return paper
        }
        let last = today.year - 1
        // 2,700 cost sharing at 2,500: the treatment cost 4,500.
        let papers = [add("Selftest Leistungsabrechnung", 2_700, Day(last, 5, 2)), add("Selftest Zahnarzt", 9_000, Day(last, 6, 2)),
                      add("Selftest Arztpraxis", 800, Day(last, 4, 2))]
        model.save()
        check("S-085 works out the costs from cost sharing, without the dentist", line(today)?.costs == 4_500, "\(line(today)?.costs ?? -1)")
        check("S-085 high costs suggest the lowest deductible", line(today)?.check?.best.deductible == 300 && line(today)?.check?.shouldChange == true)

        let october = Day(today.year, 10, 5)
        func asks(_ day: Day) -> Bool { model.deductibleAttention(today: day) != nil }
        check("S-085 comes up in October, not in summer", asks(october) && !asks(Day(today.year, 7, 1)))
        model.setExpectedCosts(0, for: policy)
        check("S-085 an amount entered by hand wins, also zero", line(today)?.costs == 0 && line(today)?.check?.shouldChange == false)
        check("S-085 1 October is a reminder", model.reminderPlan(now: Day(today.year, 9, 1).date()).contains { $0.id == "deductible-\(today.year)" })
        model.markDeductiblesChecked(for: today.year + 1)
        check("S-085 once checked it is quiet until next autumn", !asks(october) && asks(Day(today.year + 1, 10, 5))
              && !model.reminderPlan(now: Day(today.year, 9, 1).date()).contains { $0.id == "deductible-\(today.year)" })
        let copy = policy.uuid
        model.delete([policy])
        model.undoManager?.undo()
        let back = model.policies.first { $0.insurer == "Selftest Kasse" }
        check("S-085 undoing a delete keeps the entered costs", back?.expectedCosts == 0, "\(copy)")
        if let back { model.context.delete(back) }
        papers.forEach(model.context.delete)
        model.context.delete(person)
        model.settings.deductiblesChecked = checked
        model.save()
    }

    private static func spending(_ model: AppModel, today: Day) {
        func split(_ period: SpendingPeriod) -> SpendingSplit {
            let days = period.days(today: today), ledger = model.ledger(today: today)
            return SpendingSplit(SpendingSplit.categories(ledger.records, from: days.from, to: days.to),
                                 ranking: model.spendingRanking(today: today, ledger: ledger))
        }
        let before = split(.year)
        check("S-086 the slices add up to all spending", before.total > 0 && before.slices.reduce(Decimal(0)) { $0 + $1.amount } == before.total)
        let days = SpendingPeriod.year.days(today: today)
        let items = SpendingItems(records: model.ledger().records, from: days.from, to: days.to)
        check("S-086 a click on a slice lists everything in it", before.slices.allSatisfy { slice in
            items.of(slice).flatMap(\.payments).reduce(Decimal(0)) { $0 + $1.amount } == slice.amount
        })
        let report = model.yearReport()
        let ofYear = SpendingItems(records: model.ledger().records, from: report.start, to: report.end)
        check("S-086 the Year tab lists everything in a category, planned too", report.categories.allSatisfy { category in
            ofYear.of(category).payments.reduce(Decimal(0)) { $0 + $1.amount } == category.amount
        })
        let trip = Entry(summary: "Selftest trip", amount: 90_000, kind: .expense, date: today)
        trip.category = "Selftest travel"
        let move = Entry(summary: "Selftest move", amount: 70_000, kind: .transfer, date: today)
        let later = Entry(summary: "Selftest later", amount: 50_000, kind: .expense, date: today.adding(days: 1))
        [trip, move, later].forEach(model.context.insert)
        model.save()
        let after = split(.year), month = split(.thisMonth)
        check("S-086 counts what is spent, not transfers or what is planned", after.total == before.total + 90_000, "\(after.total - before.total)")
        check("S-086 a category has the same color in every period", after.slices.first?.name == "Selftest travel"
              && after.slices.first?.color == month.slices.first { $0.name == "Selftest travel" }?.color)
        [trip, move, later].forEach(model.context.delete)
        model.save()
    }

    private static func shopping(_ model: AppModel, today: Day) {
        let session = model.memberSession, before = Set(model.shoppingItems.map(\.persistentModelID))
        func made(_ name: String) -> [ShoppingItem] { model.shoppingItems.filter { $0.name == name } }
        model.shoppingText = "  Selftest Vollmilch "
        let milk = model.addShoppingItem()
        check("S-087 an item goes on the list, in the group its name says", milk?.name == "Selftest Vollmilch" && milk?.group == .groceries && model.shoppingText.isEmpty)
        model.shoppingText = "selftest vollmilch"
        check("S-087 what is on the list already isn't added twice", model.addShoppingItem() === milk && made("Selftest Vollmilch").count == 1 && model.notice != nil)
        guard let milk else { return }
        var draft = ShoppingDraft(milk)
        draft.group = .other; draft.priceText = "abc"
        model.save(draft, to: milk)
        check("S-087 a price that isn't one isn't saved", !draft.isValid && milk.group == .groceries)
        draft.priceText = "1'890.50"; draft.notes = "Bio"
        model.save(draft, to: milk)
        check("S-087 group, price and note can be changed", milk.group == .other && milk.price == Decimal(string: "1890.5") && milk.notes == "Bio")
        model.toggle(milk, today: today)
        model.shoppingText = "Selftest vollmilch"
        let again = model.addShoppingItem()
        check("S-087 bought and wanted again, it's a new item in the group it had", milk.boughtOn == today && again !== milk && again?.group == .other)
        model.toggle(milk, today: today)
        check("S-087 a tick can be taken back", !milk.isBought)
        // A member uses the whole list, not only what they added.
        let child = Member(name: "Selftest Shopper")
        model.context.insert(child)
        model.save()
        model.begin(child)
        model.shoppingText = "Selftest Kinderwagen"
        let pram = model.addShoppingItem()
        check("S-087 a member finds the list open, with everyone's items, and adds to it", model.isOpen(.shopping) && model.canCreate(.shopping)
              && pram?.addedBy == "Selftest Shopper" && pram?.group == .children && model.mayOpen(.shopping(milk.persistentModelID)))
        model.searchText = "Selftest Vollmilch"
        check("S-087 search finds an item, and opens it", model.searchResults().contains { $0.target == .shopping(milk.persistentModelID) })
        model.open(.shopping(milk.persistentModelID))
        check("S-087 a link leads to its row", model.sidebar == .shopping && model.shoppingEditing == milk.persistentModelID)
        model.begin(nil)
        check("S-087 nothing typed is left for the next person", model.shoppingText.isEmpty && model.shoppingEditing == nil)
        model.memberSession = session
        pram.map { model.toggle($0, today: today) }
        let bought = model.shoppingItems.filter(\.isBought).count
        model.removeBoughtItems()
        let removed = !model.shoppingItems.contains(where: \.isBought)
        model.notice?.undo?()
        check("S-087 what is bought goes together, and Undo brings it back", removed && model.shoppingItems.filter(\.isBought).count == bought)
        for item in model.shoppingItems where !before.contains(item.persistentModelID) && item.name.localizedCaseInsensitiveContains("selftest") { model.context.delete(item) }
        model.context.delete(child)
        model.save()
    }
}
