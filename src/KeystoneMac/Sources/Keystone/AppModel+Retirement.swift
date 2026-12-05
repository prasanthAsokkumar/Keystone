import Foundation
import SwiftData
import KeystoneKit

/// What the pension account form holds (S-027).
struct PensionDraft: Equatable {
    var editing: PersistentIdentifier?
    var name = ""
    var pillar: PensionPillar = .pillar3a
    var member: PersistentIdentifier?
    var notes = ""
    var showErrors = false

    var nameError: String? { name.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter the provider, like “VIAC 3a”.") : nil }
    var isValid: Bool { nameError == nil }

    init(pillar: PensionPillar = .pillar3a) { self.pillar = pillar }

    init(account: PensionAccount) {
        editing = account.persistentModelID
        name = account.name
        pillar = account.pillar
        member = account.member?.persistentModelID
        notes = account.notes
    }
}

/// What the yearly statement form holds (S-027).
struct StatementDraft: Equatable {
    var account: PersistentIdentifier
    var editing: PersistentIdentifier?
    var pillar: PensionPillar
    var date = Day(Day.today.year, 1, 1).date()
    var balanceText = ""
    var paidInText = ""
    var capitalText = ""
    var pensionText = ""
    var buyInText = ""
    var document: PersistentIdentifier?
    var showErrors = false

    private static func optional(_ text: String) -> Decimal?? {
        text.trimmingCharacters(in: .whitespaces).isEmpty ? .some(nil) : Money.parse(text).map { .some($0) }
    }

    var balance: Decimal? { pillar.hasSavings ? Money.parse(balanceText) : 0 }
    var balanceError: String? { (balance ?? -1) >= 0 ? nil : String(localized: "Enter the balance from the letter.") }
    var numbersError: String? {
        [paidInText, capitalText, pensionText, buyInText].contains { Self.optional($0) == nil }
            ? String(localized: "Enter amounts as numbers, or leave them empty.") : nil
    }
    var isValid: Bool { balanceError == nil && numbersError == nil }
    var paidIn: Decimal? { Self.optional(paidInText) ?? nil }
    var capital: Decimal? { Self.optional(capitalText) ?? nil }
    var pension: Decimal? { Self.optional(pensionText) ?? nil }
    var buyIn: Decimal? { Self.optional(buyInText) ?? nil }

    init(account: PensionAccount) {
        self.account = account.persistentModelID
        pillar = account.pillar
    }

    init(statement: PensionStatement, account: PensionAccount) {
        self.account = account.persistentModelID
        editing = statement.persistentModelID
        pillar = account.pillar
        date = statement.date.date()
        balanceText = statement.balance == 0 ? "" : Money.number(statement.balance)
        paidInText = statement.paidIn.map { Money.number($0) } ?? ""
        capitalText = statement.projectedCapital.map { Money.number($0) } ?? ""
        pensionText = statement.projectedPension.map { Money.number($0) } ?? ""
        buyInText = statement.buyInPotential.map { Money.number($0) } ?? ""
        document = statement.document?.persistentModelID
    }
}

extension AppModel {
    var pensionAccounts: [PensionAccount] { fetch(PensionAccount.self).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }

    func pensionAccount(_ id: PersistentIdentifier?) -> PensionAccount? { id.flatMap { context.model(for: $0) as? PensionAccount } }
    func statement(_ id: PersistentIdentifier?) -> PensionStatement? { id.flatMap { context.model(for: $0) as? PensionStatement } }

    func newPensionAccount(pillar: PensionPillar = .pillar3a, member: PersistentIdentifier? = nil) {
        closeForms()
        var draft = PensionDraft(pillar: pillar)
        draft.member = member
        pensionForm = draft
        show(.pensionAccounts)
    }

    func edit(_ account: PensionAccount) {
        closeForms()
        pensionForm = PensionDraft(account: account)
    }

    @discardableResult
    func savePensionForm() -> PensionAccount? {
        guard var draft = pensionForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            pensionForm = draft
            return nil
        }
        let account = pensionAccount(draft.editing) ?? {
            let created = PensionAccount(name: "", pillar: draft.pillar)
            created.order = (pensionAccounts.map(\.order).max() ?? -1) + 1
            context.insert(created)
            return created
        }()
        account.name = draft.name.trimmingCharacters(in: .whitespaces)
        account.pillar = draft.pillar
        account.member = member(draft.member)
        account.notes = draft.notes
        save()
        show(.pensionAccounts)
        highlighted = account.persistentModelID
        pensionForm = nil
        return account
    }

    /// Opens the statement form over the account form; Cancel or Save goes back to the account.
    func newStatement(for account: PensionAccount) {
        if account.persistentModelID != pensionForm?.editing { closeForms() }
        var draft = StatementDraft(account: account)
        // Most letters show 31 December or 1 January; start from the next year after the last one.
        if let last = account.latest?.date { draft.date = last.adding(years: 1).date() }
        statementForm = draft
    }

    func edit(_ statement: PensionStatement) {
        guard let account = statement.account else { return }
        if account.persistentModelID != pensionForm?.editing { closeForms() }
        statementForm = StatementDraft(statement: statement, account: account)
    }

    @discardableResult
    func saveStatementForm() -> PensionStatement? {
        guard var draft = statementForm, let account = pensionAccount(draft.account) else { return nil }
        guard draft.isValid, let balance = draft.balance else {
            draft.showErrors = true
            statementForm = draft
            return nil
        }
        let statement = self.statement(draft.editing) ?? {
            let created = PensionStatement(date: Day(draft.date), balance: balance)
            context.insert(created)
            created.account = account
            return created
        }()
        statement.date = Day(draft.date)
        statement.balance = balance
        statement.paidIn = draft.paidIn
        statement.projectedCapital = draft.capital
        statement.projectedPension = draft.pension
        statement.buyInPotential = draft.buyIn
        statement.document = document(draft.document)
        save()
        statementForm = nil
        return statement
    }

    func delete(_ statement: PensionStatement) {
        if statementForm?.editing == statement.persistentModelID { statementForm = nil }
        let account = statement.account, date = statement.date, balance = statement.balance, paidIn = statement.paidIn
        let capital = statement.projectedCapital, pension = statement.projectedPension, buyIn = statement.buyInPotential
        let document = statement.document
        context.delete(statement)
        save()
        registerUndo(String(localized: "Delete Statement"), notice: String(localized: "Deleted the statement of \(Formats.date(date))")) { model in
            let back = PensionStatement(date: date, balance: balance)
            back.paidIn = paidIn; back.projectedCapital = capital; back.projectedPension = pension
            back.buyInPotential = buyIn; back.document = document
            model.context.insert(back)
            back.account = account
            model.save()
            model.notice = nil
        }
    }

    func delete(_ accounts: [PensionAccount]) {
        guard !accounts.isEmpty else { return }
        // Values are read now: a deleted model can't be read when Undo runs.
        let copies = accounts.map { a in
            let name = a.name, pillar = a.pillar, member = a.member, notes = a.notes, order = a.order, createdAt = a.createdAt
            let statements = a.statements.map { ($0.date, $0.balance, $0.paidIn, $0.projectedCapital, $0.projectedPension, $0.buyInPotential, $0.document) }
            return { (context: ModelContext) in
                let copy = PensionAccount(name: name, pillar: pillar)
                copy.member = member; copy.notes = notes; copy.order = order; copy.createdAt = createdAt
                context.insert(copy)
                for s in statements {
                    let statement = PensionStatement(date: s.0, balance: s.1)
                    statement.paidIn = s.2; statement.projectedCapital = s.3; statement.projectedPension = s.4
                    statement.buyInPotential = s.5; statement.document = s.6
                    context.insert(statement)
                    statement.account = copy
                }
            }
        }
        if let editing = pensionForm?.editing, accounts.contains(where: { $0.persistentModelID == editing }) { closeForms() }
        accounts.forEach(context.delete)
        save()
        let text = accounts.count == 1 ? String(localized: "Deleted “\(accounts[0].name)”") : String(localized: "Deleted \(accounts.count) accounts")
        registerUndo(String(localized: "Delete Pension Account"), notice: text) { model in
            copies.forEach { $0(model.context) }
            model.save()
            model.notice = nil
        }
    }

    /// Retirement savings on a day: the latest statement of each account with savings (S-027).
    func retirementSavings(on day: Day = .today) -> Decimal {
        RetirementSavings.total(pensionAccounts.map { ($0.pillar, $0.figures) }, on: day)
    }
}

extension PensionPillar {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .ahv: "AHV (1st Pillar)"
        case .pensionFund: "Pension Fund (2nd Pillar)"
        case .vestedBenefits: "Vested Benefits (2nd Pillar)"
        case .pillar3a: "Pillar 3a"
        case .pillar3b: "Pillar 3b"
        }
    }

    nonisolated var shortTitle: LocalizedStringResource {
        switch self {
        case .ahv: "1st Pillar"
        case .pensionFund, .vestedBenefits: "2nd Pillar"
        case .pillar3a: "Pillar 3a"
        case .pillar3b: "Pillar 3b"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .ahv: "building.columns"
        case .pensionFund, .vestedBenefits: "briefcase"
        case .pillar3a: "banknote"
        case .pillar3b: "umbrella"
        }
    }
}

/// One member's pillar 3a this year (S-028).
struct Pillar3aYear {
    let member: Member
    let hasPensionFund: Bool
    let limit: Decimal
    /// Paid so far this year.
    let paid: Decimal
    /// Still planned this year after today.
    let planned: Decimal
    var roomLeft: Decimal { max(limit - paid - planned, 0) }
}

extension AppModel {
    /// Members with a 3a account or 3a payments: what they paid this year against the limit.
    func pillar3aYear(today: Day = .today) -> [Pillar3aYear] {
        let entries = fetch(Entry.self).filter { $0.category == SwissPension.pillar3aCategory && $0.kind == .expense }
        let accounts = pensionAccounts
        let yearStart = Day(today.year, 1, 1), yearEnd = Day(today.year, 12, 31)
        return fetch(Member.self).sorted { $0.createdAt < $1.createdAt }.compactMap { member in
            let own = entries.filter { $0.member === member }
            let hasAccount = accounts.contains { $0.member === member && $0.pillar == .pillar3a }
            guard hasAccount || !own.isEmpty else { return nil }
            let hasFund = accounts.contains { $0.member === member && $0.pillar == .pensionFund }
            return Pillar3aYear(member: member, hasPensionFund: hasFund,
                                limit: SwissPension.pillar3aLimit(year: today.year, hasPensionFund: hasFund),
                                paid: own.reduce(0) { $0 + $1.total(from: yearStart, to: today) },
                                planned: own.reduce(0) { $0 + $1.total(from: today.adding(days: 1), to: yearEnd) })
        }
    }

    /// In a month's last 7 days (not December): what is left this month, as a 3a payment for the member with most room.
    func monthEndPillar3a(today: Day = .today) -> (member: Member, amount: Decimal, leftOver: Decimal)? {
        guard SwissPension.isMonthEndWindow(today),
              let best = pillar3aYear(today: today).max(by: { $0.roomLeft < $1.roomLeft }) else { return nil }
        let left = SwissPension.monthLeftOver(ledger(today: today).records, today: today)
        let amount = SwissPension.monthEndPillar3a(leftThisMonth: left, roomLeft: best.roomLeft)
        return amount > 0 ? (best.member, amount, left) : nil
    }

    /// Adds the suggested payment as a one-time 3a expense today.
    func payIntoPillar3a(_ amount: Decimal, for member: Member, today: Day = .today) {
        let entry = Entry(summary: String(localized: "Pillar 3a \(member.name)"), amount: amount, kind: .expense, date: today)
        entry.category = SwissPension.pillar3aCategory
        entry.member = member
        context.insert(entry)
        save()
        registerUndo(String(localized: "Pay into 3a"), notice: String(localized: "Added \(Money.text(amount)) into 3a for \(member.name)")) { model in
            model.context.delete(entry)
            model.save()
            model.notice = nil
        }
    }
}

extension AppModel {
    /// Plan for 65 (S-029): each member's pension accounts with their latest letters, against today's living costs.
    func retirementPlan(today: Day = .today) -> RetirementPlan.Result {
        let accounts = pensionAccounts
        let pillar3a = pillar3aYear(today: today)
        func person(_ member: Member?) -> RetirementPlan.Person {
            let own = accounts.filter { $0.member === member }.compactMap { account -> RetirementPlan.Account? in
                guard let latest = account.latest else { return nil }
                return RetirementPlan.Account(name: account.name, pillar: account.pillar, balance: latest.balance,
                                              projectedPension: latest.projectedPension, projectedCapital: latest.projectedCapital)
            }
            let year = pillar3a.first { $0.member === member }
            return RetirementPlan.Person(name: member?.name ?? String(localized: "Household"), birthYear: member?.birthDate?.year,
                                         accounts: own, pillar3aPerYear: year.map { $0.paid + $0.planned } ?? 0)
        }
        let people = members.map(person) + [person(nil)]
        return RetirementPlan.plan(livingCostsPerMonth: ledger(today: today).summary.livingCostsPerMonth,
                                   needPercent: settings.retirementNeedPercent, people: people, thisYear: today.year)
    }
}
