import Foundation

/// One what-if change from a date on (S-059). Nothing here touches the real entries.
public struct ScenarioChange: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// A repeating entry runs at a share of its amount, like working 80%.
        case share
        /// A repeating entry stops, like a job or a subscription ending.
        case stop
        /// A new monthly income or expense, like daycare.
        case addMonthly
        /// A one-time income or expense, like a new car.
        case addOnce
    }

    public var id: UUID
    public var kind: Kind
    public var from: Day
    /// For share and stop: the entry's stable key (its uuid), so a saved scenario survives a restart.
    public var entryKey: String?
    /// For share: the new share in percent, e.g. 80.
    public var percent: Decimal
    /// For new amounts: positive; `isIncome` decides the direction.
    public var amount: Decimal
    public var isIncome: Bool
    public var description: String

    public init(id: UUID = UUID(), kind: Kind, from: Day, entryKey: String? = nil, percent: Decimal = 100,
                amount: Decimal = 0, isIncome: Bool = false, description: String = "") {
        self.id = id
        self.kind = kind
        self.from = from
        self.entryKey = entryKey
        self.percent = percent
        self.amount = amount
        self.isIncome = isIncome
        self.description = description
    }

    public var needsEntry: Bool { kind == .share || kind == .stop }

    /// Whether the change has what it needs: an entry for share and stop, an amount for new ones.
    public var isComplete: Bool {
        switch kind {
        case .share: entryKey != nil && percent >= 0
        case .stop: entryKey != nil
        case .addMonthly, .addOnce: amount > 0
        }
    }
}

public enum Scenario {
    /// The entries as they would be with the changes, in order. `id(for:)` finds the record of an entry key; new
    /// records get ids above every existing one.
    public static func apply(_ records: [EntryRecord], changes: [ScenarioChange], id: (String) -> Int?) -> [EntryRecord] {
        var result = records
        var next = (records.map(\.id).max() ?? -1) + 1
        for change in changes {
            switch change.kind {
            case .share, .stop:
                guard let key = change.entryKey, let recordID = id(key),
                      let index = result.firstIndex(where: { $0.id == recordID }) else { continue }
                let entry = result.remove(at: index)
                // Until the change the entry stays as it is…
                if entry.date < change.from {
                    var before = entry
                    before.endDate = min(entry.endDate ?? change.from.adding(days: -1), change.from.adding(days: -1))
                    result.append(before)
                }
                // …and from then on it runs at its new share.
                guard change.kind == .share, change.percent > 0, let start = firstDate(of: entry, from: change.from) else { continue }
                var after = entry
                after.id = next
                next += 1
                after.date = start
                after.amount = (entry.amount * change.percent / 100).rounded(2)
                // A month with its own amount gives way to the new share; a skipped month stays skipped.
                after.changes = entry.changes.filter { $0.value == nil }
                result.append(after)
            case .addMonthly, .addOnce:
                guard change.amount > 0 else { continue }
                result.append(EntryRecord(id: next, description: change.description, amount: change.amount,
                                          kind: change.isIncome ? .income : .expense,
                                          recurrence: change.kind == .addMonthly ? .monthly : .oneTime, date: change.from))
                next += 1
            }
        }
        return result
    }

    /// A repeating entry's first regular date on or after `from`, keeping its day of the month.
    static func firstDate(of entry: EntryRecord, from: Day) -> Day? {
        guard entry.isRecurring else { return entry.date >= from ? entry.date : nil }
        return Schedule.regularDates(entry, from: from, to: from.adding(months: entry.recurrence.intervalMonths)).first
    }
}

extension RunwaySummary {
    /// The projected cash on a day: the last projection point on or before it; nil past the projection.
    public func projectedCash(on day: Day) -> Decimal? {
        guard let last = projection.last, day <= last.date else { return nil }
        return projection.last(where: { $0.date <= day })?.balance ?? currentBalance
    }
}

extension Decimal {
    func rounded(_ places: Int) -> Decimal {
        var value = self, result = Decimal()
        NSDecimalRound(&result, &value, places, .plain)
        return result
    }
}
