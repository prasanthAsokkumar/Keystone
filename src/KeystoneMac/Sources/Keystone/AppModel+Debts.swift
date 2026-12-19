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

    func debt(_ id: PersistentIdentifier?) -> Debt? { live(id) }

    /// The debt's name, or “Debt 1” while names are hidden (S-082). Everything that shows a debt uses this; only its
    /// form has the real name.
    func shownName(of debt: Debt) -> String {
        settings.hidesDebtNames ? fetch(Debt.self).hiddenNames[debt.persistentModelID] ?? String(localized: "Debt") : debt.name
    }

    func toggleDebtNames() {
        settings.hidesDebtNames.toggle()
        save()
    }

    func newDebt() {
        closeForms()
        debtForm = DebtDraft()
        sidebar = .debts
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
        sidebar = .debts
        highlighted = debt.persistentModelID
        debtForm = nil
        return debt
    }

    func delete(_ debts: [Debt]) {
        guard !debts.isEmpty else { return }
        // Values are read now: a deleted model can't be read when Undo runs.
        let copies = debts.map { d in
            let name = d.name, balance = d.balance, start = d.start, rate = d.yearlyRate, repayment = d.repayment
            let monthly = d.monthlyPayment, first = d.firstPayment, account = d.account, member = d.member
            let notes = d.notes, order = d.order, createdAt = d.createdAt
            let payments = d.payments.map { ($0.date, $0.amount, $0.createdAt) }
            return { (context: ModelContext) in
                let copy = Debt(name: name, balance: balance, start: start)
                copy.yearlyRate = rate; copy.repayment = repayment; copy.monthlyPayment = monthly
                copy.firstPayment = first; copy.account = account; copy.member = member; copy.notes = notes
                copy.order = order; copy.createdAt = createdAt
                context.insert(copy)
                for p in payments {
                    let payment = DebtPayment(date: p.0, amount: p.1)
                    payment.createdAt = p.2
                    context.insert(payment)
                    payment.debt = copy
                }
            }
        }
        // Read before deleting: the numbers of hidden names count the debts there are.
        let text = debts.count == 1 ? String(localized: "Deleted “\(shownName(of: debts[0]))”") : String(localized: "Deleted \(debts.count) debts")
        if let editing = debtForm?.editing, debts.contains(where: { $0.persistentModelID == editing }) { debtForm = nil }
        debts.forEach(context.delete)
        save()
        registerUndo(String(localized: "Delete Debt"), notice: text) { model in
            copies.forEach { $0(model.context) }
            model.save()
            model.notice = nil
        }
    }
}

extension AppModel {
    /// Records an extra repayment, or money borrowed on top (S-024), with Undo.
    @discardableResult
    func addPayment(to debt: Debt, amount: Decimal, on date: Day, borrowed: Bool) -> DebtPayment? {
        guard amount > 0 else { return nil }
        let payment = DebtPayment(date: date, amount: borrowed ? -amount : amount)
        context.insert(payment)
        payment.debt = debt
        save()
        let text = borrowed ? String(localized: "Borrowed \(Money.exact(amount)) more on “\(shownName(of: debt))”")
            : String(localized: "Paid \(Money.exact(amount)) extra on “\(shownName(of: debt))”")
        registerUndo(borrowed ? String(localized: "Borrow More") : String(localized: "Extra Payment"), notice: text) { model in
            model.context.delete(payment)
            model.save()
            model.notice = nil
        }
        return payment
    }

    func delete(_ payment: DebtPayment) {
        let debt = payment.debt, date = payment.date, amount = payment.amount
        context.delete(payment)
        save()
        registerUndo(String(localized: "Delete Payment"), notice: String(localized: "Deleted the payment of \(Formats.date(date))")) { model in
            let back = DebtPayment(date: date, amount: amount)
            model.context.insert(back)
            back.debt = debt
            model.save()
            model.notice = nil
        }
    }
}

extension [Debt] {
    /// “Debt 1”, “Debt 2”… by when each was added, so a number stays the same however the list is sorted.
    var hiddenNames: [PersistentIdentifier: String] {
        var names: [PersistentIdentifier: String] = [:]
        for (index, debt) in sorted(by: { $0.createdAt < $1.createdAt }).enumerated() {
            names[debt.persistentModelID] = String(localized: "Debt \(index + 1)")
        }
        return names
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
