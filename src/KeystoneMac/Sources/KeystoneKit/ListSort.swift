/// How one list is sorted (S-049): a column by its name, up or down. Saved as "date-" or "name+", so a column a
/// later version drops falls back to the list's default instead of failing.
public struct ListSort: Equatable, Hashable, Sendable {
    public static let manual = ListSort(column: "manual", ascending: true)

    public var column: String
    public var ascending: Bool

    public init(column: String, ascending: Bool) {
        self.column = column
        self.ascending = ascending
    }

    public init?(text: String) {
        guard let last = text.last, last == "+" || last == "-", text.count > 1 else { return nil }
        self.init(column: String(text.dropLast()), ascending: last == "+")
    }

    public var text: String { column + (ascending ? "+" : "-") }
    public var isManual: Bool { column == ListSort.manual.column }

    /// The saved sorts, "list=column+" each, read into a lookup; unreadable ones are skipped.
    public static func read(_ saved: [String]) -> [String: ListSort] {
        var sorts: [String: ListSort] = [:]
        for line in saved {
            let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2, let sort = ListSort(text: parts[1]) { sorts[parts[0]] = sort }
        }
        return sorts
    }

    public static func write(_ sorts: [String: ListSort]) -> [String] {
        sorts.keys.sorted().map { "\($0)=\(sorts[$0]!.text)" }
    }
}

/// Manual order: drag one item onto another and it takes that place.
public enum Reorder {
    /// `ids` with `moving` taken out and put where `target` is: before it when moving up, after it when moving down,
    /// as lists do when a row is dropped on another.
    public static func move<ID: Equatable>(_ ids: [ID], _ moving: ID, onto target: ID) -> [ID] {
        guard moving != target, let from = ids.firstIndex(of: moving), let to = ids.firstIndex(of: target) else { return ids }
        var result = ids
        result.remove(at: from)
        result.insert(moving, at: to)
        return result
    }
}
