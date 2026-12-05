import Foundation
import SwiftData
import KeystoneKit

/// What the debt form holds while someone types (S-023).
struct DebtDraft: Equatable {
    var editing: PersistentIdentifier?
    var name = ""
    var balanceText = ""
    var start = Date.now
    var repayment: DebtRepayment = .monthly
    var rateText = ""
    var paymentText = ""
    var firstPayment = Day.today.monthStart.adding(months: 1).date()
    var account: PersistentIdentifier?
    var member: PersistentIdentifier?
    var notes = ""
    var showErrors = false

    var balance: Decimal? { Money.parse(balanceText) }
    var rate: Decimal? { rateText.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : Money.parse(rateText.replacingOccurrences(of: "%", with: "")) }
    var payment: Decimal? { paymentText.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : Money.parse(paymentText) }

    var nameError: String? { name.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter a name, like “Car loan”.") : nil }
    var balanceError: String? { (balance ?? 0) > 0 ? nil : String(localized: "Enter what is still owed.") }
    var rateError: String? { (rate ?? -1) >= 0 ? nil : String(localized: "Enter the interest as a number, like 4.5.") }
    var paymentError: String? {
        guard repayment == .monthly else { return (payment ?? -1) >= 0 ? nil : String(localized: "Enter an amount, or leave it empty.") }
        return (payment ?? 0) > 0 ? nil : String(localized: "Enter the monthly payment.")
    }
    var isValid: Bool { nameError == nil && balanceError == nil && rateError == nil && paymentError == nil }

    var terms: DebtTerms? {
        guard isValid, let balance, let rate, let payment else { return nil }
        return DebtTerms(name: name, balance: balance, start: Day(start), yearlyRate: rate,
                         monthlyPayment: repayment == .allAtOnce ? 0 : payment, firstPayment: Day(firstPayment),
                         interestOnly: repayment == .interestOnly)
    }

    /// "Paid off on …, CHF … interest" while typing.
    var planLine: String? {
        guard let terms else { return nil }
        let plan = DebtPlan.build(terms)
        if plan.isOpenEnded { return String(localized: "Interest of \(Money.exact(plan.steps.first?.interest ?? 0)) a month until it is repaid.") }
        guard let payoff = plan.payoffDate else { return String(localized: "The payments don’t cover the interest: this debt would keep growing.") }
        let interest = plan.steps.reduce(Decimal(0)) { $0 + $1.interest }
        return interest > 0
            ? String(localized: "Paid off on \(Formats.date(payoff)), with \(Money.exact(interest)) interest.")
            : String(localized: "Paid off on \(Formats.date(payoff)).")
    }

    init() {}

    init(debt: Debt) {
        editing = debt.persistentModelID
        name = debt.name
        balanceText = Money.number(debt.balance)
        start = debt.start.date()
        repayment = debt.repayment
        rateText = debt.yearlyRate == 0 ? "" : "\(debt.yearlyRate)"
        paymentText = debt.monthlyPayment == 0 ? "" : Money.number(debt.monthlyPayment)
        firstPayment = debt.firstPayment.date()
        account = debt.account?.persistentModelID
        member = debt.member?.persistentModelID
        notes = debt.notes
    }
}

extension AppModel {
    var debts: [Debt] { fetch(Debt.self).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }

    func debt(_ id: PersistentIdentifier?) -> Debt? { id.flatMap { context.model(for: $0) as? Debt } }

    func newDebt() {
        closeForms()
        debtForm = DebtDraft()
        show(.debts)
    }

    func edit(_ debt: Debt) {
        closeForms()
        debtForm = DebtDraft(debt: debt)
    }

    @discardableResult
    func saveDebtForm() -> Debt? {
        guard var draft = debtForm else { return nil }
        guard draft.isValid, let balance = draft.balance else {
            draft.showErrors = true
            debtForm = draft
            return nil
        }
        let debt = debt(draft.editing) ?? {
            let created = Debt(name: "", balance: balance, start: Day(draft.start))
            created.order = (debts.map(\.order).max() ?? -1) + 1
            context.insert(created)
            return created
        }()
        debt.name = draft.name.trimmingCharacters(in: .whitespaces)
        debt.balance = balance
        debt.start = Day(draft.start)
        debt.repayment = draft.repayment
        debt.yearlyRate = draft.rate ?? 0
        debt.monthlyPayment = draft.repayment == .allAtOnce ? 0 : draft.payment ?? 0
        debt.firstPayment = Day(draft.firstPayment)
        debt.account = account(draft.account)
        debt.member = member(draft.member)
        debt.notes = draft.notes
        save()
        show(.debts)
        highlighted = debt.persistentModelID
        debtForm = nil
        return debt
    }

    func delete(_ debts: [Debt]) {
        guard !debts.isEmpty else { return }
        let copies = debts.map { d in
            { (context: ModelContext) in
                let copy = Debt(name: d.name, balance: d.balance, start: d.start)
                copy.yearlyRate = d.yearlyRate; copy.repayment = d.repayment; copy.monthlyPayment = d.monthlyPayment
                copy.firstPayment = d.firstPayment; copy.account = d.account; copy.member = d.member; copy.notes = d.notes
                copy.order = d.order; copy.createdAt = d.createdAt
                context.insert(copy)
            }
        }
        if let editing = debtForm?.editing, debts.contains(where: { $0.persistentModelID == editing }) { debtForm = nil }
        debts.forEach(context.delete)
        save()
        let text = debts.count == 1 ? String(localized: "Deleted “\(debts[0].name)”") : String(localized: "Deleted \(debts.count) debts")
        registerUndo(String(localized: "Delete Debt"), notice: text) { model in
            copies.forEach { $0(model.context) }
            model.save()
            model.notice = nil
        }
    }
}

extension DebtRepayment {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .monthly: "Monthly"
        case .allAtOnce: "All at Once"
        case .interestOnly: "Interest Only"
        }
    }
}
