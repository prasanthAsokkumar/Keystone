import Foundation
import SwiftData
import KeystoneKit

/// Admin and member sign-ins (S-071). Nothing is open to a member unless it is named here: every place, tab, card,
/// form and link passes one of these checks, and the switches are exhaustive, so something new has to choose.
///
/// This hides things inside Keystone. The papers and the database stay ordinary files of the macOS account.
extension AppModel {
    /// A member is signed in, who sees only their own things. False for an admin, and while sign-ins are off.
    var isRestricted: Bool { memberSession != nil }

    /// Whether the person signed in may see something that belongs to this member (nil: shared).
    func mayRead(_ owner: Member?) -> Bool {
        Access.allows(owner: owner?.persistentModelID, signedIn: memberSession)
    }

    /// The members the person signed in may pick and see.
    func visible(_ members: [Member]) -> [Member] { members.filter(mayRead) }

    // MARK: Places

    func isOpen(_ place: SidebarItem) -> Bool { !isRestricted || place.isOpenToMembers }

    func places(in section: SidebarSection) -> [SidebarItem] { section.places.filter(isOpen) }

    func tabs(of place: SidebarItem) -> [PlaceTab] { isRestricted ? place.tabs.filter(\.isOpenToMembers) : place.tabs }

    var transactionTabs: [TransactionsTab] {
        TransactionsTab.visible(accounts: accounts.count).filter { !isRestricted || $0.isOpenToMembers }
    }

    var settingsTabs: [SettingsTab] { isRestricted ? [.appearance] : SettingsTab.allCases }

    // MARK: Forms and links

    /// The form as the person signed in may have it: a member's forms are always about their own things, and a form on
    /// anything else doesn't open.
    func permitted(_ form: InspectorForm?) -> InspectorForm? {
        guard let own = memberSession, let form else { return form }
        func owns<T: PersistentModel>(_ type: T.Type, _ id: PersistentIdentifier?, _ owner: KeyPath<T, Member?>) -> Bool {
            guard let id else { return true }
            guard let item: T = live(id) else { return false }
            return item[keyPath: owner]?.persistentModelID == own
        }
        switch form {
        case .entry(var draft):
            guard owns(Entry.self, draft.editing, \.member) else { return nil }
            if draft.kind == .transfer { draft.kind = .expense }
            draft.member = own
            return .entry(draft)
        case .document(var draft):
            guard owns(Document.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .document(draft)
        case .insurance(var draft):
            guard owns(InsurancePolicy.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .insurance(draft)
        case .contract(var draft):
            guard owns(Contract.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .contract(draft)
        case .date(var draft):
            guard owns(ImportantDate.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .date(draft)
        case .warranty(var draft):
            guard owns(Warranty.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .warranty(draft)
        case .debt(var draft):
            guard owns(Debt.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .debt(draft)
        case .asset(var draft):
            guard owns(Asset.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .asset(draft)
        case .medicine(var draft):
            guard owns(Medicine.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .medicine(draft)
        case .job(var draft):
            guard owns(Employment.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .job(draft)
        case .task(var draft):
            guard owns(TaskItem.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .task(draft)
        case .appointment(var draft):
            guard owns(Appointment.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .appointment(draft)
        case .pension(var draft):
            guard owns(PensionAccount.self, draft.editing, \.member) else { return nil }
            draft.member = own
            return .pension(draft)
        case .statement(let draft, over: _):
            return owns(PensionAccount.self, draft.account, \.member) ? form : nil
        case .member(let draft):
            return draft.editing == own ? form : nil
        case .goal:
            return nil
        }
    }

    /// Whether a link leads to something the person signed in may see.
    func mayOpen(_ link: ItemLink) -> Bool {
        guard isRestricted else { return true }
        func owner<T: PersistentModel>(_ id: PersistentIdentifier, _ path: KeyPath<T, Member?>) -> Bool {
            guard let item: T = live(id) else { return false }
            return mayRead(item[keyPath: path])
        }
        switch link {
        case .bills, .tasks, .claims, .deductibles, .shopping: return true
        case .inbox, .note, .handled: return false
        case .member(let id): return id == memberSession
        case .document(let id): return owner(id, \Document.member)
        case .entry(let id): return owner(id, \Entry.member)
        case .task(let id): return owner(id, \TaskItem.member)
        case .appointment(let id): return owner(id, \Appointment.member)
        case .policy(let id): return owner(id, \InsurancePolicy.member)
        case .contract(let id): return owner(id, \Contract.member)
        case .date(let id): return owner(id, \ImportantDate.member)
        case .warranty(let id): return owner(id, \Warranty.member)
        case .debt(let id): return owner(id, \Debt.member)
        case .asset(let id): return owner(id, \Asset.member)
        case .medicine(let id): return owner(id, \Medicine.member)
        }
    }

    // MARK: Signing in

    /// Who can sign in with a code: a role and a code set.
    var codeHolders: [Member] { members.filter { $0.accessRole != .none && !$0.codeHash.isEmpty } }

    enum SignInResult: Equatable {
        case open, wrong
        case wait(until: Date)
    }

    /// Checks a member's code and opens Keystone for them. Wrong codes are counted with the data, so a restart
    /// doesn't start the count again.
    @discardableResult
    func signIn(_ member: Member, code: String, now: Date = .now) async -> SignInResult {
        guard settings.signInsOn, isLocked, member.accessRole != .none else { return .wrong }
        if let until = member.codeBlockedUntil, until > now { return .wait(until: until) }
        let salt = member.codeSalt, hash = member.codeHash
        // The hash is slow on purpose; the window stays alive meanwhile.
        let right = await Task.detached { AccessCode.matches(code, salt: salt, hash: hash) }.value
        guard isLocked else { return .wrong }
        guard right else {
            member.codeFailures += 1
            let wait = AccessAttempts.wait(afterFailures: member.codeFailures)
            member.codeBlockedUntil = wait > 0 ? now.addingTimeInterval(wait) : nil
            save()
            return member.codeBlockedUntil.map { .wait(until: $0) } ?? .wrong
        }
        if member.codeFailures > 0 || member.codeBlockedUntil != nil {
            member.codeFailures = 0
            member.codeBlockedUntil = nil
            save()
        }
        begin(member.accessRole == .admin ? nil : member)
        return .open
    }

    /// Opens Keystone for a member, or for an admin (nil), with nothing left from whoever was signed in before.
    func begin(_ member: Member?) {
        clearSession()
        memberSession = member?.persistentModelID
        personView = memberSession
        householdMember = memberSession
        sidebar = .overview
        isLocked = false
    }

    /// Closes what was open and forgets what could be undone, so the next person finds none of it.
    func clearSession() {
        closeForms()
        aiTask?.cancel()
        qrReading?.cancel()
        paperCheckTask?.cancel()
        paperCheck = nil
        caseSheet = nil
        endPairing()
        memberToDelete = nil
        notice = nil
        undoManager?.removeAllActions()
        selection = []
        documentSelection = []
        noteSelection = nil
        highlighted = nil
        searchText = ""
        taskSearch = ""
        appointmentSearch = ""
        noteSearch = ""
        quickTask = QuickTask()
        shoppingText = ""
        shoppingGroup = nil
        shoppingEditing = nil
        personView = nil
        sidebar = .overview
    }

    // MARK: Setting it up (admins only)

    /// Turns sign-ins on, after Touch ID or the Mac's password, or off.
    @discardableResult
    func setSignIns(on: Bool) async -> Bool {
        guard !isRestricted else { return false }
        if on {
            guard authenticator.isAvailable,
                  await authenticator.authenticate(reason: String(localized: "turn on sign-ins")) else { return false }
        }
        settings.signInsOn = on
        save()
        return true
    }

    func setRole(_ role: AccessRole, of member: Member) {
        guard !isRestricted else { return }
        member.accessRole = role
        save()
    }

    /// Sets a member's code; false when it is too short.
    @discardableResult
    func setCode(_ code: String, of member: Member) -> Bool {
        guard !isRestricted, AccessCode.isLongEnough(code) else { return false }
        let salt = AccessCode.newSalt()
        let hash = AccessCode.hash(code, salt: salt)
        guard !hash.isEmpty else { return false }
        member.codeSalt = salt
        member.codeHash = hash
        member.codeFailures = 0
        member.codeBlockedUntil = nil
        if member.accessRole == .none { member.accessRole = .member }
        save()
        return true
    }
}

extension SidebarItem {
    /// Places that show each thing with its member. The others add up or mix the whole household.
    var isOpenToMembers: Bool {
        switch self {
        case .overview, .transactions, .debts, .assets, .retirement, .documents, .insurance, .contracts, .household, .agenda, .shopping: true
        case .handleIt, .netWorth, .planning, .taxes, .notes: false
        }
    }
}

extension PlaceTab {
    var isOpenToMembers: Bool {
        switch self {
        case .pensionAccounts, .contracts, .dates, .warranties, .tasks, .appointments: true
        case .inbox, .cases, .moneyFound, .planFor65, .retireEarly, .goals, .whatIf: false
        }
    }
}

extension TransactionsTab {
    /// Transfers are between the household's accounts, and the year adds everyone up.
    var isOpenToMembers: Bool {
        switch self {
        case .income, .expenses, .recurring: true
        case .transfers, .year: false
        }
    }
}

extension NewThing {
    var isOpenToMembers: Bool {
        switch self {
        case .expense, .income, .debt, .asset, .pensionAccount, .pensionStatement, .medicine, .job, .task, .appointment, .shopping,
             .document, .policy, .contract, .date, .warranty: true
        case .transfer, .account, .goal, .member, .note: false
        }
    }
}

extension LayoutPage {
    /// The cards a member gets: those made only of their own things.
    static let cardsForMembers: Set<String> = ["week", "attention", "policies", "deductible", "healthCosts", "claims"]
}
