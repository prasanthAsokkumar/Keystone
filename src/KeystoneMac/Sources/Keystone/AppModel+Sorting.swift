import Foundation
import SwiftData
import SwiftUI
import KeystoneKit

/// The lists whose sort is remembered (S-049).
enum SortedList: String, CaseIterable {
    case income, expenses, recurring, transfers, documents
    case policies, contracts, debts, assets, goals
}

/// Things people can put in their own order by dragging.
protocol ManuallyOrdered: AnyObject {
    var order: Int { get set }
    var createdAt: Date { get }
    /// What a drag carries: stable and unique within its list.
    var dragKey: String { get }
}

extension InsurancePolicy: ManuallyOrdered { var dragKey: String { uuid.uuidString } }
extension Contract: ManuallyOrdered { var dragKey: String { uuid.uuidString } }
extension Debt: ManuallyOrdered { var dragKey: String { uuid.uuidString } }
extension Asset: ManuallyOrdered { var dragKey: String { uuid.uuidString } }
extension SavingsGoal: ManuallyOrdered { var dragKey: String { String(createdAt.timeIntervalSinceReferenceDate) } }
extension TaskItem: ManuallyOrdered { var dragKey: String { "task:" + String(createdAt.timeIntervalSinceReferenceDate) } }

/// One way to sort a card list: its column name, its menu title, and how two items compare going up.
struct SortOption<Item> {
    let column: String
    let title: LocalizedStringResource
    let less: (Item, Item) -> Bool
}

extension AppModel {
    func listSort(_ list: SortedList) -> ListSort? {
        ListSort.read(settings.listSorts)[list.rawValue]
    }

    /// Remembers a list's sort; nil goes back to the list's default.
    func setListSort(_ sort: ListSort?, for list: SortedList) {
        var all = ListSort.read(settings.listSorts)
        all[list.rawValue] = sort
        let saved = ListSort.write(all)
        guard saved != settings.listSorts else { return }
        settings.listSorts = saved
        save()
    }

    /// A card list in its remembered order: by hand (the default), or by one of its columns.
    func sorted<Item: ManuallyOrdered>(_ items: [Item], list: SortedList, options: [SortOption<Item>]) -> [Item] {
        let manual = items.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }
        guard let sort = listSort(list), let option = options.first(where: { $0.column == sort.column }) else { return manual }
        // Starting from the manual order keeps ties where people put them.
        let up = manual.enumerated().sorted { a, b in
            option.less(a.element, b.element) || (!option.less(b.element, a.element) && a.offset < b.offset)
        }.map(\.element)
        return sort.ascending ? up : up.reversed()
    }

    /// Drops one item on another in a list shown by hand: it takes that place, and the list is numbered again.
    func move<Item: ManuallyOrdered>(_ key: String, onto target: Item, in items: [Item]) {
        guard let moving = items.first(where: { $0.dragKey == key }) else { return }
        let keys = Reorder.move(items.map(\.dragKey), moving.dragKey, onto: target.dragKey)
        guard keys != items.map(\.dragKey) else { return }
        for (index, key) in keys.enumerated() { items.first { $0.dragKey == key }?.order = index }
        save()
    }
}

/// A table's sortable columns by name, so a click on a column title can be saved and read back (S-049).
nonisolated struct TableColumns<Row> {
    let columns: [(name: String, comparator: (SortOrder) -> KeyPathComparator<Row>)]
    let fallback: [KeyPathComparator<Row>]

    func comparators(_ sort: ListSort?) -> [KeyPathComparator<Row>] {
        guard let sort, let column = columns.first(where: { $0.name == sort.column }) else { return fallback }
        return [column.comparator(sort.ascending ? .forward : .reverse)]
    }

    func listSort(_ comparators: [KeyPathComparator<Row>]) -> ListSort? {
        guard let first = comparators.first,
              let column = columns.first(where: { $0.comparator(.forward).keyPath == first.keyPath }) else { return nil }
        return ListSort(column: column.name, ascending: first.order == .forward)
    }
}

extension AppModel {
    /// A table's sort as a binding: read from the saved sorts, saved when a column title is clicked.
    func tableSort<Row>(_ list: SortedList, _ table: TableColumns<Row>) -> Binding<[KeyPathComparator<Row>]> {
        Binding { table.comparators(self.listSort(list)) } set: { self.setListSort(table.listSort($0), for: list) }
    }
}

/// The ways each card list sorts, besides by hand.
enum SortOptions {
    static func policies(today: Day) -> [SortOption<InsurancePolicy>] {
        [SortOption(column: "name", title: "Insurer") { $0.insurer.localizedStandardCompare($1.insurer) == .orderedAscending },
         SortOption(column: "amount", title: "Premium") { $0.yearlyPremium < $1.yearlyPremium },
         SortOption(column: "deadline", title: "Notice Deadline") {
             ($0.nextDeadline(today: today)?.cancelBy ?? Day(9999, 12, 31)) < ($1.nextDeadline(today: today)?.cancelBy ?? Day(9999, 12, 31))
         }]
    }

    static func contracts(today: Day) -> [SortOption<Contract>] {
        [SortOption(column: "name", title: "Provider") { $0.provider.localizedStandardCompare($1.provider) == .orderedAscending },
         SortOption(column: "amount", title: "Cost") { $0.yearlyCost < $1.yearlyCost },
         SortOption(column: "deadline", title: "Notice Deadline") {
             ($0.nextDeadline(today: today)?.cancelBy ?? Day(9999, 12, 31)) < ($1.nextDeadline(today: today)?.cancelBy ?? Day(9999, 12, 31))
         }]
    }

    static func debts(today: Day) -> [SortOption<Debt>] {
        [SortOption(column: "name", title: "Name") { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
         SortOption(column: "amount", title: "Owed Today") { $0.plan.owed(on: today) < $1.plan.owed(on: today) },
         SortOption(column: "date", title: "Paid Off") {
             ($0.plan.payoffDate ?? Day(9999, 12, 31)) < ($1.plan.payoffDate ?? Day(9999, 12, 31))
         }]
    }

    static func assets(today: Day) -> [SortOption<Asset>] {
        [SortOption(column: "name", title: "Name") { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
         SortOption(column: "amount", title: "Value") { $0.value(on: today) < $1.value(on: today) }]
    }

    static let goals: [SortOption<SavingsGoal>] = [
        SortOption(column: "name", title: "Name") { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
        SortOption(column: "amount", title: "Target") { $0.target < $1.target },
        SortOption(column: "date", title: "Target Date") { ($0.targetDate ?? Day(9999, 12, 31)) < ($1.targetDate ?? Day(9999, 12, 31)) },
    ]
}

/// "Sort By" for a card list: Manual or a column, then Ascending or Descending. Tables sort by their column titles.
struct SortMenu<Item>: View {
    @Environment(AppModel.self) private var model
    let list: SortedList
    let options: [SortOption<Item>]

    var body: some View {
        let sort = model.listSort(list) ?? .manual
        Menu("Sort By", systemImage: "arrow.up.arrow.down") {
            Picker("Sort By", selection: Binding { sort.column } set: { column in
                let first = column == ListSort.manual.column ? nil : ListSort(column: column, ascending: true)
                model.setListSort(first, for: list)
            }) {
                Text("Manual").tag(ListSort.manual.column)
                ForEach(options, id: \.column) { Text($0.title).tag($0.column) }
            }
            .pickerStyle(.inline)
            if !sort.isManual {
                Divider()
                Picker("Order", selection: Binding { sort.ascending } set: { up in
                    model.setListSort(ListSort(column: sort.column, ascending: up), for: list)
                }) {
                    Text("Ascending").tag(true)
                    Text("Descending").tag(false)
                }
                .pickerStyle(.inline)
            }
        }
        .labelStyle(.iconOnly)
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(sort.isManual ? String(localized: "Sort this list. In Manual order, drag a row onto another to move it.")
                            : String(localized: "Sort this list"))
    }
}

extension View {
    /// In a list shown by hand, the row can be dragged onto another row to take its place.
    func reorderable<Item: ManuallyOrdered>(_ item: Item, in items: [Item], when manual: Bool) -> some View {
        modifier(Reorderable(item: item, items: items, manual: manual))
    }
}

private struct Reorderable<Item: ManuallyOrdered>: ViewModifier {
    @Environment(AppModel.self) private var model
    let item: Item
    let items: [Item]
    let manual: Bool

    func body(content: Content) -> some View {
        if manual {
            content
                // A String puts real text on the drag pasteboard, which AppKit needs for every drag.
                .draggable(item.dragKey)
                .dropDestination(for: String.self) { keys, _ in
                    guard let key = keys.first, items.contains(where: { $0.dragKey == key }) else { return false }
                    model.move(key, onto: item, in: items)
                    return true
                }
        } else {
            content
        }
    }
}
