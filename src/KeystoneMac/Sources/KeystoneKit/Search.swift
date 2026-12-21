import Foundation

/// What a search result is (S-046), in the order kinds are listed when results score the same: the few things a
/// household keeps first, the many entries last.
public enum SearchKind: String, CaseIterable, Sendable {
    case member, policy, contract, handled, document, date, warranty, debt, asset, task, appointment, shopping, note, entry
}

/// One thing search can find. `title` counts most; `fields` (sender, notes, a document's text…) are searched too.
public struct SearchItem<Target> {
    public var kind: SearchKind
    public var title: String
    public var detail: String
    public var fields: [String]
    /// Newer things come first among equally good matches.
    public var date: Day?
    public var target: Target

    public init(kind: SearchKind, title: String, detail: String = "", fields: [String] = [], date: Day? = nil, target: Target) {
        self.kind = kind
        self.title = title
        self.detail = detail
        self.fields = fields
        self.date = date
        self.target = target
    }
}

/// Search everything: every word typed must appear somewhere in the item; the best matches come first.
public enum Search {
    public static let limit = 100

    public static func words(_ query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Nil when a word is missing. Otherwise, per word: 3 when a word of the title starts with it, 2 when the title
    /// contains it, 1 when only the detail or the other fields do.
    public static func score(_ words: [String], title: String, detail: String = "", fields: [String] = []) -> Int? {
        guard !words.isEmpty else { return nil }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let titleWords = title.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        var total = 0
        for word in words {
            if titleWords.contains(where: { $0.range(of: word, options: options.union(.anchored)) != nil }) {
                total += 3
            } else if title.range(of: word, options: options) != nil {
                total += 2
            } else if ([detail] + fields).contains(where: { $0.range(of: word, options: options) != nil }) {
                total += 1
            } else {
                return nil
            }
        }
        return total
    }

    /// The items that match, best first, then by kind, newest and title; at most `limit`.
    public static func results<T>(_ items: [SearchItem<T>], query: String, limit: Int = limit) -> [SearchItem<T>] {
        let words = words(query)
        let order = Dictionary(uniqueKeysWithValues: SearchKind.allCases.enumerated().map { ($1, $0) })
        return items.compactMap { item in
            score(words, title: item.title, detail: item.detail, fields: item.fields).map { (item, $0) }
        }
        .sorted { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            if a.0.kind != b.0.kind { return order[a.0.kind]! < order[b.0.kind]! }
            if a.0.date != b.0.date { return (a.0.date ?? Day(1, 1, 1)) > (b.0.date ?? Day(1, 1, 1)) }
            if a.0.title != b.0.title { return a.0.title.localizedStandardCompare(b.0.title) == .orderedAscending }
            return a.0.detail.localizedStandardCompare(b.0.detail) == .orderedAscending
        }
        .prefix(limit).map(\.0)
    }
}
