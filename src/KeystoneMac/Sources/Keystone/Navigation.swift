import Foundation
import SwiftUI

/// The sidebar places, in sidebar order (docs/DESIGN.md §2). Snapshot mode walks through every case.
enum SidebarItem: String, CaseIterable, Identifiable {
    case overview, handleIt
    case transactions, debts, assets, netWorth, retirement, planning
    case documents, insurance, taxes, contracts
    case household, agenda, shopping, notes

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .overview: "Overview"
        case .handleIt: "Handle It"
        case .transactions: "Transactions"
        case .debts: "Debts"
        case .assets: "Assets"
        case .netWorth: "Net Worth"
        case .retirement: "Retirement"
        case .planning: "Planning"
        case .documents: "Documents"
        case .insurance: "Insurance"
        case .taxes: "Taxes"
        case .contracts: "Contracts & Dates"
        case .household: "Household"
        case .agenda: "Agenda"
        case .shopping: "Shopping"
        case .notes: "Notes"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .handleIt: "envelope"
        case .transactions: "list.bullet.rectangle"
        case .debts: "creditcard"
        case .assets: "chart.pie"
        case .netWorth: "chart.line.uptrend.xyaxis"
        case .retirement: "shield.lefthalf.filled"
        case .planning: "target"
        case .documents: "doc.text"
        case .insurance: "umbrella"
        case .taxes: "building.columns"
        case .contracts: "calendar.badge.clock"
        case .household: "person.2"
        case .agenda: "checklist"
        case .shopping: "cart"
        case .notes: "note.text"
        }
    }

    var section: SidebarSection {
        switch self {
        case .overview, .handleIt: .top
        case .transactions, .debts, .assets, .netWorth, .retirement, .planning: .money
        case .documents, .insurance, .taxes, .contracts: .paperwork
        case .household, .agenda, .shopping, .notes: .home
        }
    }

    /// The Go menu: ⌘1…⌘9 in sidebar order, then ⌃⌘1…⌃⌘3 for the Home places. Handle It came later and has ⌘0,
    /// Assets, Net Worth and Shopping came later too and have ⌃⌘4 to ⌃⌘6, so the others kept theirs.
    var shortcut: KeyboardShortcut {
        switch self {
        case .handleIt: return KeyboardShortcut("0", modifiers: .command)
        case .assets: return KeyboardShortcut("4", modifiers: [.command, .control])
        case .netWorth: return KeyboardShortcut("5", modifiers: [.command, .control])
        case .shopping: return KeyboardShortcut("6", modifiers: [.command, .control])
        default: break
        }
        let index = Self.allCases.filter { ![.handleIt, .assets, .netWorth, .shopping].contains($0) }.firstIndex(of: self)!
        if index < 9 { return KeyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command) }
        return KeyboardShortcut(KeyEquivalent(Character(String(index - 8))), modifiers: [.command, .control])
    }

    /// The tabs under the title. Transactions has its own (`TransactionsTab`); one tab or none shows no picker.
    var tabs: [PlaceTab] {
        switch self {
        case .handleIt: [.inbox, .cases, .moneyFound]
        case .retirement: [.pensionAccounts, .planFor65, .retireEarly]
        case .contracts: [.contracts, .dates, .warranties]
        case .agenda: [.tasks, .appointments]
        case .planning: [.goals, .whatIf]
        default: []
        }
    }
}

enum SidebarSection: CaseIterable {
    case top, money, paperwork, home

    var title: LocalizedStringResource? {
        switch self {
        case .top: nil
        case .money: "Money"
        case .paperwork: "Paperwork"
        case .home: "Home"
        }
    }

    var places: [SidebarItem] { SidebarItem.allCases.filter { $0.section == self } }
}

/// The tabs of every place but Transactions.
enum PlaceTab: String, CaseIterable, Identifiable {
    case inbox, cases, moneyFound
    case pensionAccounts, planFor65, retireEarly
    case contracts, dates, warranties
    case tasks, appointments
    case goals, whatIf

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .inbox: "Inbox"
        case .cases: "Cases"
        case .moneyFound: "Money Found"
        case .pensionAccounts: "Accounts"
        case .planFor65: "Plan for 65"
        case .retireEarly: "Retire Early"
        case .contracts: "Contracts"
        case .dates: "Important Dates"
        case .warranties: "Warranties"
        case .tasks: "Tasks"
        case .appointments: "Appointments"
        case .goals: "Savings Goals"
        case .whatIf: "What If"
        }
    }

    var place: SidebarItem { SidebarItem.allCases.first { $0.tabs.contains(self) }! }
}

extension AppModel {
    /// The tab a place shows: the one used last, or its first.
    func tab(of place: SidebarItem) -> PlaceTab? {
        let open = tabs(of: place)
        return placeTabs[place].flatMap { open.contains($0) ? $0 : nil } ?? open.first
    }

    func show(_ tab: PlaceTab) {
        if self.tab(of: tab.place) != tab && GridProbes.enabled { GridProbes.shared.removeAll() }
        placeTabs[tab.place] = tab
        sidebar = tab.place
    }

    /// The current place has tabs to step through (⌘[ / ⌘]).
    var hasTabs: Bool {
        switch sidebar ?? .overview {
        case .transactions: true
        case let place: tabs(of: place).count > 1
        }
    }

    /// Previous or next tab of the current place, going round.
    func stepTab(by step: Int) {
        let place = sidebar ?? .overview
        if place == .transactions {
            let tabs = transactionTabs
            guard let index = tabs.firstIndex(of: transactionsTab) else { return }
            transactionsTab = tabs[(index + step + tabs.count) % tabs.count]
        } else {
            let tabs = tabs(of: place)
            guard let current = tab(of: place), let index = tabs.firstIndex(of: current) else { return }
            placeTabs[place] = tabs[(index + step + tabs.count) % tabs.count]
        }
    }

    /// Tabs reopen after a relaunch. Test and snapshot stores leave the real choice alone.
    static func savedTabs() -> [SidebarItem: PlaceTab] {
        guard !Store.isOverridden, let saved = UserDefaults.standard.dictionary(forKey: "place.tabs") as? [String: String] else { return [:] }
        var tabs: [SidebarItem: PlaceTab] = [:]
        for (place, tab) in saved {
            if let place = SidebarItem(rawValue: place), let tab = PlaceTab(rawValue: tab), place.tabs.contains(tab) { tabs[place] = tab }
        }
        return tabs
    }

    func saveTabs() {
        guard !Store.isOverridden else { return }
        var saved = Dictionary(uniqueKeysWithValues: placeTabs.map { ($0.key.rawValue, $0.value.rawValue) })
        saved[SidebarItem.transactions.rawValue] = transactionsTab.rawValue
        UserDefaults.standard.set(saved, forKey: "place.tabs")
    }
}

extension TransactionsTab {
    /// Transfers only once there are two accounts to move money between.
    static func visible(accounts: Int) -> [TransactionsTab] {
        allCases.filter { $0 != .transfers || accounts > 1 }
    }

    static func saved() -> TransactionsTab {
        guard !Store.isOverridden, let saved = UserDefaults.standard.dictionary(forKey: "place.tabs") as? [String: String],
              let raw = saved[SidebarItem.transactions.rawValue] else { return .income }
        return TransactionsTab(rawValue: raw) ?? .income
    }
}

/// The tabs of the current place as a segmented control in the toolbar's centre.
struct PlaceTabsPicker: View {
    @Environment(AppModel.self) private var model
    let place: SidebarItem

    var body: some View {
        let tabs = model.tabs(of: place)
        if tabs.count > 1 {
            Picker("Tab", selection: Binding { model.tab(of: place) ?? tabs[0] } set: { model.placeTabs[place] = $0 }) {
                ForEach(tabs) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .help("Previous and next tab: Command-[ and Command-]")
        }
    }
}
