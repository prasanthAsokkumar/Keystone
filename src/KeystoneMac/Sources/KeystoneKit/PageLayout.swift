import Foundation

/// A page whose cards can be moved and folded (S-063).
public enum LayoutPage: String, CaseIterable, Sendable {
    case overview, insurance

    /// The cards in their first order.
    public var sections: [String] {
        switch self {
        case .overview: ["week", "attention", "moneyFound", "money", "spending", "pillar3a", "comingUp", "cash"]
        case .insurance: ["policies", "deductible", "healthCosts", "claims", "cover"]
        }
    }
}

/// The order and folds of one page's cards, as the user left them.
public struct PageLayout: Equatable, Sendable {
    public var order: [String]
    public var folded: Set<String>

    public init(order: [String] = [], folded: Set<String> = []) {
        self.order = order
        self.folded = folded
    }

    /// Every card of the page in the saved order. A card the saved order doesn't know (new in a later version) goes
    /// after the card it follows by default, so it shows up where it was designed to.
    public func arranged(_ defaults: [String]) -> [String] {
        var result = order.filter(defaults.contains)
        for (index, key) in defaults.enumerated() where !result.contains(key) {
            let before = defaults[..<index].last(where: result.contains)
            result.insert(key, at: before.flatMap { result.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
        }
        return result
    }

    /// Moves a card one place up (−1) or down (+1) among the cards shown now: past a hidden card would look like
    /// nothing happened.
    public mutating func move(_ key: String, by offset: Int, shown: [String], defaults: [String]) {
        var all = arranged(defaults)
        let visible = all.filter(shown.contains)
        guard let index = visible.firstIndex(of: key), visible.indices.contains(index + offset) else { return }
        let neighbour = visible[index + offset]
        all.removeAll { $0 == key }
        guard let at = all.firstIndex(of: neighbour) else { return }
        all.insert(key, at: offset < 0 ? at : at + 1)
        order = all
    }

    public static func canMove(_ key: String, by offset: Int, shown: [String]) -> Bool {
        guard let index = shown.firstIndex(of: key) else { return false }
        return shown.indices.contains(index + offset)
    }

    public mutating func toggleFold(_ key: String) {
        if folded.contains(key) { folded.remove(key) } else { folded.insert(key) }
    }

    public var isDefault: Bool { order.isEmpty && folded.isEmpty }
}

/// Layouts kept with the household's settings as lines: "overview.order=week,money", "overview.folded=cash".
public enum PageLayouts {
    public static func read(_ lines: [String], page: LayoutPage) -> PageLayout {
        func values(_ name: String) -> [String] {
            let prefix = "\(page.rawValue).\(name)="
            guard let line = lines.first(where: { $0.hasPrefix(prefix) }) else { return [] }
            return line.dropFirst(prefix.count).split(separator: ",").map(String.init)
        }
        return PageLayout(order: values("order"), folded: Set(values("folded")))
    }

    public static func write(_ layout: PageLayout, page: LayoutPage, into lines: [String]) -> [String] {
        var kept = lines.filter { !$0.hasPrefix("\(page.rawValue).") }
        if !layout.order.isEmpty { kept.append("\(page.rawValue).order=\(layout.order.joined(separator: ","))") }
        if !layout.folded.isEmpty { kept.append("\(page.rawValue).folded=\(layout.folded.sorted().joined(separator: ","))") }
        return kept
    }
}
