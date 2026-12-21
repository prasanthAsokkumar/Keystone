import Foundation
import SwiftData
import KeystoneKit
import SwiftUI

/// App-wide state that menus, toolbars and views share, and every change to the data.
@Observable
final class AppModel {
    let container: ModelContainer
    var sidebar: SidebarItem? = .overview {
        // Snapshot mode: the page that left may not run onDisappear, so its layout probes would leak into the next.
        didSet {
            if let sidebar, !isOpen(sidebar) { self.sidebar = .overview }
            if oldValue != sidebar && GridProbes.enabled { GridProbes.shared.removeAll() }
        }
    }
    var transactionsTab: TransactionsTab = TransactionsTab.saved() {
        didSet {
            if isRestricted, !transactionsTab.isOpenToMembers { transactionsTab = .income }
            saveTabs()
        }
    }
    /// The tab each place shows, so a place reopens the tab used last (S-010).
    var placeTabs: [SidebarItem: PlaceTab] = AppModel.savedTabs() { didSet { saveTabs() } }
    /// The form in the inspector; nil when the inspector is closed. Each form's own property is in InspectorForm.swift.
    var inspector: InspectorForm? {
        didSet {
            // A member's forms are always about their own things (S-071).
            if isRestricted {
                let allowed = permitted(inspector)
                if allowed != inspector { inspector = allowed }
            }
            if oldValue == nil, inspector != nil { panelReopens = 0; checkPanelShown() }
        }
    }
    /// How often the open form's panel was opened again after a "collapsed" report (see `panelReported`).
    @ObservationIgnored var panelReopens = 0
    var documentSelection: Set<PersistentIdentifier> = []
    /// The person view (S-037): every page shows only this member's items; nil shows everyone.
    var personView: PersistentIdentifier? {
        didSet {
            if let memberSession, personView != memberSession { personView = memberSession }
            if let personView { householdMember = personView }
        }
    }
    /// The member signed in, who sees only their own things; nil for an admin, and while sign-ins are off (S-071).
    var memberSession: PersistentIdentifier? {
        didSet { if memberSession != nil { closeSheets() } }
    }
    /// The quick-add row on Agenda ▸ Tasks (S-042); bumping the counter puts the cursor in it.
    var quickTask = QuickTask()
    var quickTaskFocus = 0
    var taskFilter = TaskFilter.toDo
    var taskSearch = ""
    /// The row above the shopping list: what is typed, and its group; nil lets the name decide.
    var shoppingText = ""
    var shoppingGroup: ShoppingGroup?
    /// The page puts the cursor there once it shows.
    var wantsShoppingFocus = false
    /// The item whose form is open beside its row.
    var shoppingEditing: PersistentIdentifier?
    var appointmentFilter = AppointmentFilter.upcoming
    var appointmentSearch = ""
    /// Notes (S-050): the open note, the list's search and project, and a counter that puts the cursor in the title.
    var noteSelection: PersistentIdentifier?
    var noteSearch = ""
    var noteProject: String?
    var noteFocus = 0
    var noteSaveTask: Task<Void, Never>?
    /// Search everything (S-046): the text in the toolbar's field, and a counter that puts the cursor in it (⌘F).
    var searchText = ""
    var searchFocus = 0
    /// The member Household shows (S-034); nil for the first.
    var householdMember: PersistentIdentifier?
    /// The member waiting for "Delete?" to be confirmed.
    var memberToDelete: PersistentIdentifier?
    /// The list of many files to file at once (S-014).
    var bulkImport: BulkImport?
    /// Reading QR-bills of files just added (S-015); the self-test waits for it.
    var qrReading: Task<Void, Never>?
    /// The local AI reading a paper (S-060): what it is reading, so the form can say so; the self-test waits for it.
    var aiReading: URL?
    var aiTask: Task<Void, Never>?
    /// "Check Filed Papers" (S-061): what it is reading now ("Reading 2 of 5: …"); nil when not checking.
    var paperCheck: String?
    var paperCheckTask: Task<Void, Never>?
    /// A stand-in model for the self-test, so it never needs Ollama.
    var aiOverride: (any AIModel)?
    /// Live prices (S-062): fetching now, what the last round said, when it ran, and a fake feed for the self-test.
    var fetchingPrices = false
    var priceStatus: String?
    var priceProblem = false
    var lastPriceFetch: Date?
    var priceTask: Task<Void, Never>?
    var priceFeedOverride: (any PriceFeed)?
    /// Reading the words of filed documents (S-016).
    var textReading: Task<Void, Never>?
    var accountSheet: AccountDraft? { didSet { if isRestricted, accountSheet != nil { accountSheet = nil } } }
    /// Import Bank Statement (S-048): the open panel, then the bookings to tick.
    var pickingStatement = false { didSet { if isRestricted, pickingStatement { pickingStatement = false } } }
    var statementReview: StatementReview? { didSet { if isRestricted, statementReview != nil { statementReview = nil } } }
    var showImport = false { didSet { if isRestricted, showImport { showImport = false } } }
    /// The case being written or followed (S-066); nil when its sheet is closed.
    var caseSheet: CaseDraft? { didSet { if isRestricted, caseSheet != nil { caseSheet = nil } } }
    /// The open panel of Add Documents… (⌘O).
    var pickingDocuments = false
    var notice: Notice?
    /// The row just added or saved, highlighted for a moment.
    var highlighted: PersistentIdentifier?
    /// The year the Taxes page shows (S-031).
    var taxYear = Day.today.year
    /// The financial year Transactions ▸ Year shows, by the calendar year it starts in; nil for the current one (S-033).
    var reportStartYear: Int?
    var selection: Set<PersistentIdentifier> = []
    /// The Calendar app (S-044). Test and snapshot stores get an in-memory calendar, never the person's real ones.
    var calendarStore: any CalendarStore = Store.isOverridden ? MemoryCalendar() : MacCalendar()
    var lastCalendarSync: Date?
    var calendarSyncError: String?
    var calendarSyncTask: Task<Void, Never>?
    /// macOS notifications (S-045); test and snapshot stores keep them in memory.
    var notifications: any NotificationScheduler = Store.isOverridden ? MemoryNotifications() : MacNotifications()
    /// What is scheduled now, soonest first, for Settings.
    var plannedReminders: [PlannedNotification] = []
    var reminderTask: Task<Void, Never>?
    /// Backups (S-052): one at a time; `backupVersion` redraws Settings after each.
    var isBackingUp = false
    /// The documents folder is changing and its files are on their way (S-069), and how the last change went.
    var folderProgress: FolderProgress?
    var folderResult: FolderResult?
    var backupError: String?
    var backupVersion = 0
    var backupTask: Task<Void, Never>?
    /// Scans in the documents folder's Inbox waiting to be filed (S-053).
    var inboxFiles: [URL] = []
    var inboxTask: Task<Void, Never>?
    /// The same scans, read and prepared for approval (S-068), and the reading going on; the self-test waits for it.
    var mail: [MailItem] = []
    var mailTask: Task<Void, Never>?
    /// The app lock (S-051). Test and snapshot stores never show a Touch ID prompt.
    var isLocked = false
    var isUnlocking = false
    var authenticator: any Authenticator = Store.isOverridden ? MemoryAuthenticator() : MacAuthenticator()
    var lockObservers: [NSObjectProtocol] = []
    /// Bumped after every save (ours, Undo's, the calendar sync's). Views that compute from the whole household read
    /// it to redraw, instead of holding queries they don't use.
    private(set) var dataVersion = 0
    /// Retirement ▸ Retire Early's Try It (S-083): kept until the app quits.
    var earlyTrial = EarlyRetirement.Trial()
    /// The window's undo manager, handed over by the window when it opens.
    var undoManager: UndoManager?
    /// Settings reopens on the last tab. Test and snapshot runs leave it alone.
    var settingsTab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settings.tab") ?? "") ?? .general {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(settingsTab.rawValue, forKey: "settings.tab") } }
    }

    /// Phones (S-072): the code being shown, the Mac's end of the link, and why it isn't there.
    var phonePairing: PhonePairing?
    /// Where Sign In on a Phone is open: the window or Settings.
    var phoneSignIn: PhoneSignInPlace?
    @ObservationIgnored var phoneServer: PhoneServer?
    var phoneProblem: String?

    init(container: ModelContainer) {
        self.container = container
        // Locked before the window draws, so nothing shows for a moment at launch.
        if !Store.isOverridden { isLocked = isLockOn }
    }

    var context: ModelContext { container.mainContext }

    // MARK: Reading

    func fetch<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    /// The stored model, or nil once it is deleted: the only way to turn an identifier back into a model.
    /// `context.model(for:)` hands out a deleted one too, and touching that one ends the app; undo steps and open
    /// forms can hold such identifiers.
    func live<T: PersistentModel>(_ id: PersistentIdentifier?) -> T? {
        guard let id else { return nil }
        var one = FetchDescriptor<T>(predicate: #Predicate { $0.persistentModelID == id })
        one.fetchLimit = 1
        if let found = try? context.fetch(one).first { return found }
        // A model not saved yet has a temporary identifier, which a predicate doesn't find.
        return fetch(T.self).first { $0.persistentModelID == id }
    }

    var accounts: [Account] { fetch(Account.self).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }

    var settings: HouseholdSettings {
        if let existing = fetch(HouseholdSettings.self).first { return existing }
        let created = HouseholdSettings()
        context.insert(created)
        return created
    }

    func ledger(today: Day = .today) -> Ledger {
        Ledger(accounts: accounts, entries: fetch(Entry.self), debts: fetch(Debt.self),
               hidesDebtNames: settings.hidesDebtNames, today: today,
               financialYearStartMonth: settings.financialYearStartMonth)
    }

    func entry(_ id: PersistentIdentifier) -> Entry? { live(id) }
    func account(_ id: PersistentIdentifier?) -> Account? { live(id) }
    func member(_ id: PersistentIdentifier?) -> Member? { live(id) }

    // MARK: Entries

    /// Opens an empty form, its type from the current tab (Income on Income…).
    func newEntry(kind: EntryKind? = nil) {
        closeForms()
        var draft = EntryDraft()
        let tab = sidebar == .transactions ? transactionsTab : nil
        draft.kind = kind ?? (tab == .income ? .income : tab == .transfers ? .transfer : .expense)
        if kind == nil, tab == .recurring { draft.recurrence = .monthly }
        draft.account = accounts.first?.persistentModelID
        if draft.kind == .transfer { draft.toAccount = accounts.dropFirst().first?.persistentModelID }
        entryForm = draft
    }

    func edit(_ entry: Entry) {
        closeForms()
        entryForm = EntryDraft(entry: entry)
        entryForm?.changesOpen = !entry.changes.isEmpty
    }

    /// Item ▸ Change One Time…: the selected repeating entry's form, on its next time (S-041).
    func changeOneTime(_ entry: Entry) {
        guard entry.recurrence.isRecurring else { return }
        edit(entry)
        entryForm?.startChange()
    }

    var selectedRepeatingEntry: Entry? {
        guard sidebar == .transactions, selection.count == 1, let entry = selection.first.flatMap(entry),
              entry.recurrence.isRecurring else { return nil }
        return entry
    }

    /// Adds or saves the form's entry. A new entry leaves the form open and empty for the next one.
    @discardableResult
    func saveEntryForm() -> Entry? {
        guard var draft = entryForm else { return nil }
        guard draft.isValid, let amount = draft.amount else {
            draft.showErrors = true
            entryForm = draft
            return nil
        }
        let entry = draft.editing.flatMap(entry) ?? Entry(summary: "", amount: 0, kind: draft.kind, date: draft.day)
        if draft.editing == nil { context.insert(entry) }
        entry.kind = draft.kind
        entry.summary = draft.summary.trimmingCharacters(in: .whitespaces)
        entry.amount = amount
        entry.category = draft.kind == .transfer ? "" : Categories.stored(draft.category)
        entry.recurrence = draft.recurrence
        entry.date = draft.day
        entry.endDate = draft.endDay
        entry.account = account(draft.account)
        entry.toAccount = draft.kind == .transfer ? account(draft.toAccount) : nil
        entry.member = draft.kind == .transfer ? nil : member(draft.member)
        // A change on a date the entry no longer has (new start or how often) would never show, so it goes.
        entry.changes = draft.changes.filter { draft.isRegular($0.date) }
        if draft.kind == .transfer, entry.summary.isEmpty {
            entry.summary = String(localized: "Transfer")
        }
        save()
        // A saved entry opens the tab it belongs to.
        sidebar = .transactions
        transactionsTab = TransactionsTab.of(kind: entry.kind, recurrence: entry.recurrence)
        highlighted = entry.persistentModelID
        selection = [entry.persistentModelID]
        if draft.editing == nil {
            var next = EntryDraft()
            next.kind = draft.kind
            next.account = draft.account
            next.toAccount = draft.toAccount
            next.recurrence = draft.recurrence
            next.date = draft.date
            entryForm = next
        } else {
            entryForm = nil
        }
        return entry
    }

    /// Deletes entries at once; Undo (the notice or ⌘Z) brings them back unchanged.
    func delete(_ entries: [Entry]) {
        guard !entries.isEmpty else { return }
        let copies = entries.map(EntryCopy.init)
        let text: String
        if entries.count == 1, let entry = entries.first {
            text = entry.recurrence.isRecurring
                ? String(localized: "Deleted “\(entry.summary)” and its future times")
                : String(localized: "Deleted “\(entry.summary)”")
        } else {
            text = String(localized: "Deleted \(entries.count) entries")
        }
        if let form = entryForm?.editing, entries.contains(where: { $0.persistentModelID == form }) { entryForm = nil }
        entries.forEach(context.delete)
        selection = []
        save()
        registerUndo(String(localized: "Delete Entry"), notice: text) { model in
            let restored = copies.map { $0.restore(into: model.context) }
            model.save()
            model.selection = Set(restored.map(\.persistentModelID))
            model.notice = nil
        }
    }

    // MARK: Accounts

    func newAccount(inSettings: Bool = false) {
        var draft = AccountDraft()
        draft.inSettings = inSettings
        accountSheet = draft
    }

    /// The account sheet as one window shows it: the main window's or the Settings window's.
    func accountSheet(inSettings: Bool) -> Binding<AccountDraft?> {
        Binding { [self] in accountSheet?.inSettings == inSettings ? accountSheet : nil } set: { [self] in
            if $0 == nil, accountSheet?.inSettings == inSettings { accountSheet = nil } else if let new = $0 { accountSheet = new }
        }
    }

    func editAccount(_ account: Account) {
        var draft = AccountDraft()
        draft.inSettings = true
        draft.editing = account.persistentModelID
        draft.name = account.name
        draft.kind = account.kind
        draft.iban = account.iban
        draft.balanceText = Money.number(ledger().balance(of: account))
        draft.overdraftText = account.overdraftLimit == 0 ? "" : Money.number(account.overdraftLimit)
        accountSheet = draft
    }

    /// Adds or saves the sheet's account. "Balance Today" becomes the opening balance that leads to it.
    @discardableResult
    func saveAccountSheet() -> Account? {
        guard var draft = accountSheet else { return nil }
        guard draft.isValid, let balance = draft.balance, let overdraft = draft.overdraft else {
            draft.showErrors = true
            accountSheet = draft
            return nil
        }
        let account = self.account(draft.editing) ?? {
            let created = Account(name: "", kind: draft.kind, order: (accounts.map(\.order).max() ?? -1) + 1)
            context.insert(created)
            return created
        }()
        account.name = draft.name.trimmingCharacters(in: .whitespaces)
        account.kind = draft.kind
        account.iban = draft.iban.isEmpty ? "" : Iban.formatted(draft.iban)
        account.overdraftLimit = max(0, overdraft)
        save()
        account.openingBalance = ledger().openingBalance(matching: balance, for: account)
        save()
        accountSheet = nil
        return account
    }

    /// Sets the account's Balance Today to what the bank shows. Entries stay as they are.
    func matchBalance(of account: Account, to bankBalance: Decimal) {
        let before = account.openingBalance
        account.openingBalance = ledger().openingBalance(matching: bankBalance, for: account)
        save()
        let id = account.persistentModelID
        registerUndo(String(localized: "Match Bank Balance"),
                     notice: String(localized: "Balance of \(account.name) matched to \(Money.text(bankBalance))")) { model in
            model.account(id)?.openingBalance = before
            model.save()
            model.notice = nil
        }
    }

    // MARK: Saving and undo

    func save() {
        do { try context.save() } catch { print("Keystone could not save: \(error)") }
        dataVersion += 1
        // Anything saved may move a reminder; planning waits for a quiet moment.
        scheduleReminders()
    }

    func registerUndo(_ name: String, notice text: String, _ undo: @escaping (AppModel) -> Void) {
        undoManager?.registerUndo(withTarget: self) { undo($0) }
        undoManager?.setActionName(name)
        let manager = undoManager
        notice = Notice(text: text) { [weak self] in
            if let manager, manager.canUndo { manager.undo() } else if let self { undo(self) }
        }
    }
}

/// Everything about an entry, so Undo can bring a deleted one back unchanged.
private struct EntryCopy {
    let summary, category: String
    let amount: Decimal
    let kind: EntryKind
    let recurrence: Recurrence
    let date: Day
    let endDate: Day?
    let account, toAccount: Account?
    let member: Member?
    let changes: [TimeChange]
    let bankReference: String?
    let createdAt: Date

    init(_ entry: Entry) {
        summary = entry.summary; category = entry.category; amount = entry.amount; kind = entry.kind
        recurrence = entry.recurrence; date = entry.date; endDate = entry.endDate; account = entry.account
        toAccount = entry.toAccount; member = entry.member; changes = entry.changes
        bankReference = entry.bankReference; createdAt = entry.createdAt
    }

    func restore(into context: ModelContext) -> Entry {
        let entry = Entry(summary: summary, category: category, amount: amount, kind: kind, recurrence: recurrence,
                          date: date, endDate: endDate, account: account, toAccount: toAccount, member: member)
        entry.changes = changes
        entry.bankReference = bankReference
        entry.createdAt = createdAt
        context.insert(entry)
        return entry
    }
}
