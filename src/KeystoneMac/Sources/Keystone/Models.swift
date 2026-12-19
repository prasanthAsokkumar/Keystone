import Foundation
import SwiftData
import KeystoneKit

/// One person in the household. Shared things have no member.
@Model
final class Member {
    var name: String = ""
    var birthDate: Day?
    // Contacts and health basics (S-034): kept only on this Mac.
    var phone: String = ""
    var email: String = ""
    var ahvNumber: String = ""
    /// The church tax is paid to (S-077), a `TaxChurch` raw value; empty for none.
    var taxChurch: String = ""
    var bloodType: String = ""
    var allergies: String = ""
    var conditions: String = ""
    var familyDoctor: String = ""
    var emergencyContact: String = ""
    /// Medicines go with the member (S-035).
    @Relationship(deleteRule: .cascade, inverse: \Medicine.member) var medicines: [Medicine] = []
    /// Jobs go with the member too (S-036).
    @Relationship(deleteRule: .cascade, inverse: \Employment.member) var jobs: [Employment] = []
    /// Cases stay and become shared (S-066). These inverses make a delete clear the case's link at once; without them
    /// the case would still hold the deleted thing, and reading that ends the app.
    @Relationship(deleteRule: .nullify, inverse: \HandledCase.member) var cases: [HandledCase] = []
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()
    /// Signing in to Keystone (S-071): what they may see, and their code as a salted hash, never the code itself.
    /// Kept as text: an enum added later is NULL for the members of an older database, whatever its default.
    var accessRoleName: String = "none"
    var accessRole: AccessRole {
        get { AccessRole(rawValue: accessRoleName) ?? .none }
        set { accessRoleName = newValue.rawValue }
    }
    var codeSalt: Data = Data()
    var codeHash: Data = Data()
    /// Wrong codes in a row, and until when the next try has to wait.
    var codeFailures: Int = 0
    var codeBlockedUntil: Date?

    init(name: String, birthDate: Day? = nil) {
        self.name = name
        self.birthDate = birthDate
    }
}

/// A bank account, savings account, credit card or cash.
@Model
final class Account {
    var name: String = ""
    var kind: AccountKind = AccountKind.current
    var iban: String = ""
    /// The balance before the first entry. People never see it: they enter "Balance Today" (S-001, S-009).
    var openingBalance: Decimal = 0
    var overdraftLimit: Decimal = 0
    /// The first account (lowest order) is where entries without an account belong.
    var order: Int = 0
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()

    init(name: String, kind: AccountKind, iban: String = "", openingBalance: Decimal = 0, overdraftLimit: Decimal = 0, order: Int = 0) {
        self.name = name
        self.kind = kind
        self.iban = iban
        self.openingBalance = openingBalance
        self.overdraftLimit = overdraftLimit
        self.order = order
    }
}

/// One time of a recurring entry that differs: another amount, or skipped (amount nil).
struct TaxAssessment: Codable, Hashable {
    var year: Int
    var amount: Decimal
}

struct TimeChange: Codable, Hashable {
    var date: Day
    var amount: Decimal?
    var note: String = ""
}

/// One income, expense or transfer, once or recurring.
@Model
final class Entry {
    var summary: String = ""
    var category: String = ""
    var amount: Decimal = 0
    var kind: EntryKind = EntryKind.expense
    var recurrence: Recurrence = Recurrence.oneTime
    var date: Day = Day(2026, 1, 1)
    var endDate: Day?
    @Relationship(deleteRule: .nullify) var account: Account?
    @Relationship(deleteRule: .nullify) var toAccount: Account?
    @Relationship(deleteRule: .nullify) var member: Member?
    var changes: [TimeChange] = []
    /// The bank's reference, so a statement can't be imported twice (S-048).
    var bankReference: String?
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()

    init(summary: String, category: String = "", amount: Decimal, kind: EntryKind, recurrence: Recurrence = .oneTime,
         date: Day, endDate: Day? = nil, account: Account? = nil, toAccount: Account? = nil, member: Member? = nil) {
        self.summary = summary
        self.category = category
        self.amount = amount
        self.kind = kind
        self.recurrence = recurrence
        self.date = date
        self.endDate = endDate
        self.account = account
        self.toAccount = toAccount
        self.member = member
    }
}

/// The tabs of Transactions, in the order they show.
enum TransactionsTab: String, CaseIterable, Identifiable {
    case income, expenses, recurring, transfers, year

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .income: "Income"
        case .expenses: "Expenses"
        case .recurring: "Recurring"
        case .transfers: "Transfers"
        case .year: "Year"
        }
    }

    /// The tab an entry is listed on.
    static func of(kind: EntryKind, recurrence: Recurrence) -> TransactionsTab {
        switch kind {
        case .income: .income
        case .transfer: .transfers
        case .expense: recurrence.isRecurring ? .recurring : .expenses
        }
    }
}

/// Household-wide choices kept with the data (not in UserDefaults, so test stores never touch the real ones).
@Model
final class HouseholdSettings {
    /// The month the financial year starts in, 1 = January.
    var financialYearStartMonth: Int = 1
    /// True once the Earlier Keystone import was offered (imported or "Start Empty").
    var importOffered: Bool = false
    /// True once the earlier app's debts were brought over, at launch or by Add Missing Debts: done once, so a debt
    /// deleted here later doesn't come back.
    var earlierDebtsAdded: Bool = false
    /// The same for the other areas (insurance, documents, tasks, notes…).
    var earlierAreasAdded: Bool = false
    /// The documents folder; empty means the default, `~/Documents/Keystone` (S-011).
    var documentsFolder: String = ""
    /// Your Cover rows marked "doesn't apply" (insurance kinds' raw values) (S-019).
    var hiddenCover: [String] = []
    /// "Needs your attention" kinds switched off with its filter (S-039), by `AttentionKind` raw value.
    var hiddenAttention: [String] = []
    /// Ask for Touch ID or the Mac's password to open Keystone (S-051).
    var lockOn: Bool = false
    /// Everyone signs in: admins see everything, members only their own things (S-071). Locks like `lockOn`.
    var signInsOn: Bool = false
    /// This Mac's name on the Wi-Fi for phones (S-072), random; empty until the first phone is paired.
    var phoneService: String = ""
    /// How each list is sorted (S-049), "list=column+" each; kept with the data so it survives a restart.
    var listSorts: [String] = []
    /// The what-if changes being tried (S-059), as JSON; kept until the user clears them.
    var scenario: String = ""
    /// Read papers with a local model in Ollama (S-060); off until the user turns it on.
    var aiOn: Bool = false
    /// Value shares, funds and crypto at today's price (S-062); off until the user turns it on, as it goes online.
    var livePrices: Bool = false
    var aiModel: String = "qwen2.5vl:7b"
    var aiEndpoint: String = "http://localhost:11434"
    /// Papers "Check Filed Papers" has read (S-061), by uuid: read again, an old premium letter would bring back an old premium.
    var checkedPapers: [String] = []
    /// Overview's and Insurance's card order and folds (S-063), as "page.order=…" and "page.folded=…" lines.
    var pageLayout: [String] = []
    /// The Calendar app calendar appointments sync with (S-044); empty while sync is off.
    var syncCalendarID: String = ""
    /// Events of appointments deleted in Keystone, to delete in Calendar at the next sync.
    var deletedEventKeys: [String] = []
    /// macOS notifications for what's due (S-045), at this hour of the day.
    var remindersOn: Bool = false
    var reminderHour: Int = 8
    /// Debts show their names; off until switched on, so they are “Debt 1”, “Debt 2”… (S-082).
    var showsDebtNames: Bool = false
    var hidesDebtNames: Bool { !showsDebtNames }
    /// The Payoff Plan (S-084): what goes to debts on top each month and once now, and whether long debts like a mortgage are left out.
    var payoffExtra: Decimal = 0
    var payoffOnce: Decimal = 0
    var payoffSkipsLong: Bool = false
    /// The year whose deductibles were last marked as checked (S-085).
    var deductiblesChecked: Int = 0
    /// Past years' total tax, from the assessment or final bill (S-032).
    var taxAssessments: [TaxAssessment] = []
    /// A tax rate in percent, entered by hand for when there is no assessment yet.
    var taxRate: Decimal?
    /// The commune tax is paid in (S-077), by its federal number; 0 takes it from the address on letters.
    var taxCommune: Int = 0
    /// Two adults who aren't married each file their own return.
    var taxSeparately: Bool = false
    /// Deductions entered on Taxes (S-078), one line each: "2026 commuting 1200".
    var taxExtras: [String] = []
    /// What was checked under Money You May Be Entitled To (S-081), one line each: "ahvGaps 2026-12-19".
    var entitlements: [String] = []
    /// The account money for big bills is kept in, and the monthly transfer into it (S-079), by uuid; empty for none.
    var reserveAccount: String = ""
    var reserveTransfer: String = ""
    /// Your address on letters (S-066), street and town on their own lines.
    var letterAddress: String = ""
    /// The name last signed with.
    var letterName: String = ""
    /// What was read from the scans still in the inbox (S-068), as JSON by file hash, so each is read only once.
    var mailReadings: Data?
    /// Money Found results marked "Not a Problem" (S-067), by their key.
    var dismissedFindings: [String] = []
    /// Plan for 65: the share of today's living costs needed in retirement (S-029).
    var retirementNeedPercent: Int = 80
    /// Retire Early (S-083): spending once stopped as a share of today's, the yearly return after inflation and the share of
    /// the savings spent each year, both in percent, and the year to stop by; 0 for no goal.
    var earlySpendPercent: Int = 100
    var earlyReturn: Double = 2.5
    var earlyWithdrawal: Double = 3.5
    var earlyGoalYear: Int = 0
    var earlyCountsAHV: Bool = true

    init() {}
}

/// A bill, letter or other paper. The file lives in the documents folder; this holds its details and path.
@Model
final class Document {
    var title: String = ""
    var kind: DocumentKind = DocumentKind.other
    /// Who sent it: the company or office.
    var sender: String = ""
    @Relationship(deleteRule: .nullify) var member: Member?
    /// The date printed on it.
    var date: Day = Day(2026, 1, 1)
    /// Amount to pay; bills and invoices only.
    var amount: Decimal?
    var dueDate: Day?
    var paidOn: Day?
    var notes: String = ""
    /// Relative to the documents folder, with "/" separators. Empty when filed without a file.
    var path: String = ""
    /// SHA-256 of the file as filed, to notice the same file again (S-014).
    var fileHash: String = ""
    /// From a QR-bill (S-015).
    var paymentIban: String = ""
    var paymentReference: String = ""
    /// The expense made from this bill (S-012).
    @Relationship(deleteRule: .nullify) var expense: Entry?
    /// A medical bill at the health insurer (S-080): when it was sent, when the answer came, and what was paid back.
    var claimSentOn: Day?
    var claimDoneOn: Day?
    var claimPaidBack: Decimal?
    /// The insurer got it directly, or it isn't covered.
    var claimNotNeeded: Bool = false
    /// Followed although it doesn't look like a medical bill.
    var claimTracked: Bool = false
    /// The file's words, so search finds them (S-016); read in the background after filing.
    var text: String = ""
    var textRead: Bool = false
    /// The parts of a bill paid in instalments (S-013); empty for a bill paid at once.
    @Relationship(deleteRule: .cascade, inverse: \Instalment.document) var instalments: [Instalment] = []
    /// Where the user put it by drag (S-058); `auto` lists it by its type, title and sender.
    var section: PaperSection = PaperSection.auto
    /// Cases about this bill, and those it is the letter, reminder or answer of (S-066; see `Member.cases`).
    @Relationship(deleteRule: .nullify, inverse: \HandledCase.bill) var billCases: [HandledCase] = []
    @Relationship(deleteRule: .nullify, inverse: \HandledCase.letter) var letterCases: [HandledCase] = []
    @Relationship(deleteRule: .nullify, inverse: \HandledCase.reminder) var reminderCases: [HandledCase] = []
    @Relationship(deleteRule: .nullify, inverse: \HandledCase.answer) var answerCases: [HandledCase] = []
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()

    init(title: String, kind: DocumentKind, date: Day) {
        self.title = title
        self.kind = kind
        self.date = date
    }

    var isPaid: Bool { paidOn != nil }
    /// A bill or invoice with an amount not paid yet.
    var isOpenBill: Bool { kind.isPayable && !isPaid && (amount ?? 0) > 0 }

    var hasInstalments: Bool { !instalments.isEmpty }
    var partsInOrder: [Instalment] { instalments.sorted { ($0.dueDate, $0.createdAt) < ($1.dueDate, $1.createdAt) } }
    var progress: InstalmentPlan.Progress { InstalmentPlan.progress(partsInOrder.map { ($0.dueDate, $0.amount, $0.paidOn) }) }
    /// The part to pay next; nil without a plan or once all are paid.
    var nextInstalment: Instalment? { progress.nextIndex.map { partsInOrder[$0] } }
    /// Open bills use these, never `dueDate` and `amount`: with instalments they are the next part's.
    var nextDueDate: Day? { hasInstalments ? progress.nextDueDate : dueDate }
    var nextAmount: Decimal { hasInstalments ? progress.nextAmount : amount ?? 0 }
    var amountLeft: Decimal { !isOpenBill ? 0 : hasInstalments ? progress.amountLeft : amount ?? 0 }

    var isInsurancePaper: Bool { Drops.isInsurance(section: section, guessed: PaperTopic.isInsurance(kind: kind, title: title, sender: sender)) }
    var isTaxPaper: Bool { Drops.isTax(section: section, guessed: PaperTopic.isTax(title: title, sender: sender)) }
    func canBeThrownAway(today: Day) -> Bool {
        RetentionGuide.canBeThrownAway(kind: kind, date: date, paidOn: paidOn, isOpenBill: isOpenBill, today: today)
    }
}

/// One part of a bill paid in instalments, with its own date, amount, expense and tick (S-013).
@Model
final class Instalment {
    var dueDate: Day = Day(2026, 1, 1)
    var amount: Decimal = 0
    var paidOn: Day?
    var document: Document?
    /// Its one-time expense, when the bill's payments are in the expenses.
    @Relationship(deleteRule: .nullify) var expense: Entry?
    var createdAt: Date = Date.now

    init(dueDate: Day, amount: Decimal) {
        self.dueDate = dueDate
        self.amount = amount
    }
}

/// An insurance policy: what it costs, when its term ends and by when it must be cancelled (S-017).
@Model
final class InsurancePolicy {
    var insurer: String = ""
    var kind: InsuranceKind = InsuranceKind.other
    @Relationship(deleteRule: .nullify) var member: Member?
    var policyNumber: String = ""
    /// Per `premiumRecurrence`.
    var premium: Decimal = 0
    var premiumRecurrence: Recurrence = Recurrence.yearly
    /// The last day of the current term, like 31 December.
    var termEnd: Day?
    var renews: Bool = true
    var noticeMonths: Int = 3
    /// Basic health insurance's yearly deductible (Franchise), for health costs (S-018).
    var deductible: Decimal?
    /// Medical costs expected a year (S-085), entered by hand; nil takes what the bills say.
    var expectedCosts: Decimal?
    var notes: String = ""
    /// The repeating expense that pays the premium.
    @Relationship(deleteRule: .nullify) var premiumEntry: Entry?
    /// The paper the policy was last saved from (S-061), so "Check Filed Papers" skips it.
    @Relationship(deleteRule: .nullify) var paper: Document?
    @Relationship(deleteRule: .nullify, inverse: \HandledCase.policy) var cases: [HandledCase] = []
    var order: Int = 0
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()

    init(insurer: String, kind: InsuranceKind) {
        self.insurer = insurer
        self.kind = kind
    }

    var yearlyPremium: Decimal { Premiums.yearly(premium, every: premiumRecurrence) }
    func nextDeadline(today: Day) -> (end: Day, cancelBy: Day)? {
        NoticeDeadline.next(termEnd: termEnd, renews: renews, noticeMonths: noticeMonths, today: today)
    }
    func hasEnded(today: Day) -> Bool { !renews && (termEnd.map { $0 < today } ?? false) }
}

/// A contract that isn't insurance: phone, internet, rent, gym… with when it must be cancelled (S-020).
@Model
final class Contract {
    var provider: String = ""
    var kind: ContractKind = ContractKind.other
    @Relationship(deleteRule: .nullify) var member: Member?
    /// Per `costRecurrence`; 0 when there is none to track.
    var cost: Decimal = 0
    var costRecurrence: Recurrence = Recurrence.monthly
    /// The last day of the current term; nil for a contract that can be cancelled any time.
    var termEnd: Day?
    var renews: Bool = true
    var noticeMonths: Int = 1
    var customerNumber: String = ""
    var notes: String = ""
    /// The repeating expense that pays it.
    @Relationship(deleteRule: .nullify) var costEntry: Entry?
    @Relationship(deleteRule: .nullify, inverse: \HandledCase.contract) var cases: [HandledCase] = []
    var order: Int = 0
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()

    init(provider: String, kind: ContractKind) {
        self.provider = provider
        self.kind = kind
    }

    var yearlyCost: Decimal { Premiums.yearly(cost, every: costRecurrence) }
    func nextDeadline(today: Day) -> (end: Day, cancelBy: Day)? {
        NoticeDeadline.next(termEnd: termEnd, renews: renews, noticeMonths: noticeMonths, today: today)
    }
    func hasEnded(today: Day) -> Bool { !renews && (termEnd.map { $0 < today } ?? false) }
}

/// A date to act on in time, like a passport running out (S-021).
@Model
final class ImportantDate {
    var title: String = ""
    var kind: ImportantDateKind = ImportantDateKind.other
    @Relationship(deleteRule: .nullify) var member: Member?
    var date: Day = Day(2026, 1, 1)
    var leadDays: Int = 14
    /// 0 when it doesn't repeat.
    var repeatMonths: Int = 0
    var notes: String = ""
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()

    init(title: String, kind: ImportantDateKind, date: Day) {
        self.title = title
        self.kind = kind
        self.date = date
    }

    func next(today: Day) -> Day { ImportantDates.next(date, repeatMonths: repeatMonths, today: today) }
    func remindOn(today: Day) -> Day { ImportantDates.remindOn(next(today: today), leadDays: leadDays) }
}

/// Something bought, where and when, and until when it is covered, with its receipt (S-022).
@Model
final class Warranty {
    var item: String = ""
    var store: String = ""
    var purchased: Day = Day(2026, 1, 1)
    var price: Decimal = 0
    var months: Int = 24
    @Relationship(deleteRule: .nullify) var member: Member?
    /// The receipt among the filed documents.
    @Relationship(deleteRule: .nullify) var receipt: Document?
    @Relationship(deleteRule: .nullify, inverse: \HandledCase.warranty) var cases: [HandledCase] = []
    var notes: String = ""
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()

    init(item: String, purchased: Day) {
        self.item = item
        self.purchased = purchased
    }

    var until: Day { WarrantyTerm.until(purchased: purchased, months: months) }
}

/// How a debt is repaid (S-023). Stored by raw value.
enum DebtRepayment: String, Codable, CaseIterable {
    case monthly, allAtOnce, interestOnly
}

/// A loan: what is owed on a day, its interest and how it is repaid (S-023).
@Model
final class Debt {
    var name: String = ""
    /// Owed on `start`.
    var balance: Decimal = 0
    var start: Day = Day(2026, 1, 1)
    var yearlyRate: Decimal = 0
    var repayment: DebtRepayment = DebtRepayment.monthly
    var monthlyPayment: Decimal = 0
    /// The first payment, or the due date when paid all at once.
    var firstPayment: Day = Day(2026, 2, 1)
    /// The account the payments go out of; nil for the main account.
    @Relationship(deleteRule: .nullify) var account: Account?
    @Relationship(deleteRule: .nullify) var member: Member?
    var notes: String = ""
    var order: Int = 0
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()
    /// Paid on top of the plan, or borrowed more (S-024).
    @Relationship(deleteRule: .cascade, inverse: \DebtPayment.debt) var payments: [DebtPayment] = []

    init(name: String, balance: Decimal, start: Day) {
        self.name = name
        self.balance = balance
        self.start = start
    }

    var terms: DebtTerms {
        DebtTerms(name: name, balance: balance, start: start, yearlyRate: yearlyRate,
                  monthlyPayment: repayment == .allAtOnce ? 0 : monthlyPayment,
                  firstPayment: firstPayment, interestOnly: repayment == .interestOnly,
                  extras: payments.sorted { $0.createdAt < $1.createdAt }.map { ($0.date, $0.amount) })
    }

    var plan: DebtPlan { DebtPlan.build(terms) }
}

/// A payment on top of a debt's plan; negative when more was borrowed (S-024).
@Model
final class DebtPayment {
    var date: Day = Day(2026, 1, 1)
    var amount: Decimal = 0
    var debt: Debt?
    var createdAt: Date = Date.now

    init(date: Day, amount: Decimal) {
        self.date = date
        self.amount = amount
    }

    var isBorrowing: Bool { amount < 0 }
}

/// Something of value: shares, crypto, property, a vehicle, money lent… with its values over time (S-025).
@Model
final class Asset {
    var name: String = ""
    var kind: AssetKind = AssetKind.other
    @Relationship(deleteRule: .nullify) var member: Member?
    /// Bank, broker or exchange.
    var institution: String = ""
    /// Ticker or coin, for shares and crypto.
    var symbol: String = ""
    /// The last live price (S-062): as quoted, its currency, in francs, and when it was quoted.
    var lastPrice: Decimal?
    var priceCurrency: String = ""
    var lastPriceCHF: Decimal?
    var priceUpdatedAt: Date?
    var soldOn: Day?
    var notes: String = ""
    var order: Int = 0
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()
    @Relationship(deleteRule: .cascade, inverse: \AssetValue.asset) var values: [AssetValue] = []
    @Relationship(deleteRule: .cascade, inverse: \AssetUnit.asset) var units: [AssetUnit] = []

    init(name: String, kind: AssetKind) {
        self.name = name
        self.kind = kind
    }

    var valueLines: [(date: Day, value: Decimal)] { values.map { ($0.date, $0.value) }.sorted { $0.date < $1.date } }
    var latest: AssetValue? { values.max { $0.date < $1.date } }
    /// Worth on a day: nothing once sold.
    func value(on day: Day) -> Decimal {
        if let soldOn, soldOn <= day { return 0 }
        return AssetValues.value(on: day, in: valueLines) ?? 0
    }
    func units(on day: Day) -> Decimal { AssetUnits.units(on: day, lines: units.map { ($0.date, $0.units) }) }
}

/// One value of an asset on a day.
@Model
final class AssetValue {
    var date: Day = Day(2026, 1, 1)
    var value: Decimal = 0
    var note: String = ""
    var asset: Asset?

    init(date: Day, value: Decimal) {
        self.date = date
        self.value = value
    }
}

/// Units bought, vested or sold (negative) on a day.
@Model
final class AssetUnit {
    var date: Day = Day(2026, 1, 1)
    var units: Decimal = 0
    var note: String = ""
    var asset: Asset?

    init(date: Day, units: Decimal) {
        self.date = date
        self.units = units
    }
}

/// A retirement account of one member: AHV, pension fund, vested benefits, 3a or 3b (S-027).
@Model
final class PensionAccount {
    /// Usually the provider, like "Pensionskasse Basel-Stadt" or "VIAC 3a".
    var name: String = ""
    var pillar: PensionPillar = PensionPillar.pillar3a
    @Relationship(deleteRule: .nullify) var member: Member?
    var notes: String = ""
    var order: Int = 0
    var createdAt: Date = Date.now
    var uuid: UUID = UUID()
    @Relationship(deleteRule: .cascade, inverse: \PensionStatement.account) var statements: [PensionStatement] = []

    init(name: String, pillar: PensionPillar) {
        self.name = name
        self.pillar = pillar
    }

    var figures: [StatementFigure] { statements.map { StatementFigure(date: $0.date, balance: $0.balance) } }
    var latest: PensionStatement? { statements.max { $0.date < $1.date } }
}

/// What one yearly letter said about an account.
@Model
final class PensionStatement {
    /// The day the figures are valid on, usually 31 December or 1 January.
    var date: Day = Day(2026, 1, 1)
    /// Money saved up (Altersguthaben) or the account balance.
    var balance: Decimal = 0
    var paidIn: Decimal?
    /// Pension fund: projected savings at 65.
    var projectedCapital: Decimal?
    /// Pension fund or AHV: projected pension a year from 65.
    var projectedPension: Decimal?
    /// Pension fund: how much can still be bought in.
    var buyInPotential: Decimal?
    var account: PensionAccount?
    @Relationship(deleteRule: .nullify) var document: Document?

    init(date: Day, balance: Decimal) {
        self.date = date
        self.balance = balance
    }
}

/// Something to save towards (S-030). Its progress is an account's balance, or an amount kept by hand.
@Model
final class SavingsGoal {
    var name: String = ""
    var target: Decimal = 0
    var targetDate: Day?
    /// The account the money is kept in; nil to track by hand in `saved`.
    @Relationship(deleteRule: .nullify) var account: Account?
    var saved: Decimal = 0
    /// The monthly transfer added with one click, so it isn't offered twice.
    @Relationship(deleteRule: .nullify) var transfer: Entry?
    var order: Int = 0
    var createdAt: Date = Date.now

    init(name: String, target: Decimal) {
        self.name = name
        self.target = target
    }
}

/// A medicine someone takes: dose and times, supply counted on a day, and the prescription (S-035).
@Model
final class Medicine {
    /// "Ibuprofen", "Euthyrox".
    var name: String = ""
    /// "400 mg", "50 µg".
    var strength: String = ""
    var member: Member?
    /// Units each time, like 1 or 0.5 tablets.
    var dose: Decimal = 1
    /// "tablet", "capsule", "drops", "puff".
    var unit: String = ""
    var morning: Bool = false
    var noon: Bool = false
    var evening: Bool = false
    var night: Bool = false
    var asNeeded: Bool = false
    /// What it's for, like "Thyroid".
    var reason: String = ""
    var prescribedBy: String = ""
    var startedOn: Day?
    /// The last day of a course such as antibiotics; nil while taken for good.
    var endsOn: Day?
    var stock: Decimal?
    var countedOn: Day?
    /// Units in one pack, added by "Refilled".
    var packSize: Decimal?
    /// A repeat prescription (Dauerrezept) is valid until this day.
    var prescriptionUntil: Day?
    var notes: String = ""
    var createdAt: Date = Date.now

    init(name: String) {
        self.name = name
    }

    var supply: MedicineSupply {
        MedicineSupply(dose: dose, morning: morning, noon: noon, evening: evening, night: night, asNeeded: asNeeded,
                       stock: stock, countedOn: countedOn)
    }

    func hasStopped(today: Day) -> Bool { endsOn.map { $0 < today } ?? false }
}

/// How someone tells work they're ill.
enum SickReportChannel: String, Codable, CaseIterable, Identifiable {
    case phone, email, text, portal
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .phone: "phone.arrow.up.right"
        case .email: "envelope"
        case .text: "message"
        case .portal: "globe"
        }
    }
}

/// A job: whom to tell when ill and by when, the certificate rule and the insurers (S-036).
@Model
final class Employment {
    var member: Member?
    var employer: String = ""
    var role: String = ""
    /// Percent of full time.
    var workload: Int = 100
    var startedOn: Day?
    var endedOn: Day?
    var phone: String = ""
    var managerName: String = ""
    var managerPhone: String = ""
    var managerEmail: String = ""
    var hrName: String = ""
    var hrPhone: String = ""
    var hrEmail: String = ""
    var reportBy: SickReportChannel = SickReportChannel.phone
    /// "Before 08:00", as minutes after midnight; nil when the contract names no time.
    var reportBeforeMinutes: Int?
    var certificateFromDay: Int = 3
    /// The daily sickness allowance insurer (Krankentaggeld); empty means the Bern scale applies.
    var sickPayInsurer: String = ""
    var accidentInsurer: String = ""
    var notes: String = ""
    var createdAt: Date = Date.now

    init(employer: String) {
        self.employer = employer
    }

    func hasEnded(today: Day) -> Bool { endedOn.map { $0 < today } ?? false }

    /// Whom to tell first: the manager, else HR, else the employer's number.
    var firstContact: (name: String, phone: String, email: String) {
        if !managerName.isEmpty || !managerPhone.isEmpty || !managerEmail.isEmpty { return (managerName, managerPhone, managerEmail) }
        if !hrName.isEmpty || !hrPhone.isEmpty || !hrEmail.isEmpty { return (hrName, hrPhone, hrEmail) }
        return ("", phone, "")
    }
}

/// Something to do, optionally by a due date and for a member (S-042).
@Model
final class TaskItem {
    var title: String = ""
    var notes: String = ""
    var due: Day?
    /// Who does it; nil is anyone in the household.
    var member: Member?
    var completedOn: Day?
    var repeatRule: TaskRepeat = TaskRepeat.never
    /// The place among tasks due the same day, set by dragging (S-058).
    var order: Int = 0
    var createdAt: Date = Date.now

    init(title: String, due: Day? = nil) {
        self.title = title
        self.due = due
    }

    var state: TaskState { TaskState(due: due, completedOn: completedOn) }
    var isDone: Bool { completedOn != nil }
}

/// The doctor, a parents' evening, a viewing (S-043). Calendar fields are for the sync with the Calendar app (S-044).
@Model
final class Appointment {
    var title: String = ""
    var place: String = ""
    var notes: String = ""
    /// For an all-day appointment, midnight of its first day.
    var start: Date = Date.now
    /// For an all-day appointment, midnight of its last day.
    var end: Date = Date.now
    var isAllDay: Bool = false
    var member: Member?
    /// Minutes before the start to be reminded; nil for no reminder.
    var remindMinutesBefore: Int?
    var createdAt: Date = Date.now
    /// When it was last changed in Keystone; the later change wins in the sync.
    var updatedAt: Date = Date.now
    var calendarID: String?
    var calendarEventKey: String?
    var syncedAt: Date?

    init(title: String, start: Date, end: Date, isAllDay: Bool = false) {
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
    }

    var time: AppointmentTime { AppointmentTime(start: start, end: end, isAllDay: isAllDay) }
}

/// A note with an optional project, saved as it is typed (S-050).
@Model
final class Note {
    var title: String = ""
    var body: String = ""
    /// "Holidays", "Home"… Empty for a note without a project.
    var project: String = ""
    var isPinned: Bool = false
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(title: String = "", body: String = "", project: String = "") {
        self.title = title
        self.body = body
        self.project = project
    }
}
