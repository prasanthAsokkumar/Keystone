import Foundation

/// One thing on a day of "This week" (S-038).
public struct WeekItem: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        case appointment, task, bill, payment, deadline, medicine
    }

    public var kind: Kind
    public var day: Day
    public var title: String
    /// "19:00" for a timed appointment; sorts the day.
    public var time: String?
    /// Still to do after its day (a task, an unpaid bill): it moves onto today instead of disappearing.
    public var carriesOver: Bool

    public init(kind: Kind, day: Day, title: String, time: String? = nil, carriesOver: Bool = false) {
        self.kind = kind
        self.day = day
        self.title = title
        self.time = time
        self.carriesOver = carriesOver
    }
}

/// Seven days from today, each with its items; overdue things sit on today.
public struct WeekPlan: Sendable, Equatable {
    public struct DayPlan: Sendable, Equatable {
        public var day: Day
        public var items: [WeekItem]
        /// How many of today's items were due before today.
        public var overdue: Int
    }

    public var days: [DayPlan]

    public var isEmpty: Bool { days.allSatisfy { $0.items.isEmpty } }

    public func count(_ kinds: Set<WeekItem.Kind>) -> Int { days.reduce(0) { $0 + $1.items.filter { kinds.contains($0.kind) }.count } }

    public static func build(_ items: [WeekItem], today: Day) -> WeekPlan {
        let last = today.adding(days: 6)
        var days = (0..<7).map { DayPlan(day: today.adding(days: $0), items: [], overdue: 0) }
        for item in items {
            if item.day < today {
                guard item.carriesOver else { continue }
                days[0].items.append(item)
                days[0].overdue += 1
            } else if item.day <= last {
                days[item.day.dayNumber - today.dayNumber].items.append(item)
            }
        }
        // Overdue first, then timed appointments by time, then the rest in kind order.
        for i in days.indices {
            days[i].items.sort { a, b in
                let ao = a.day < today, bo = b.day < today
                if ao != bo { return ao }
                switch (a.time, b.time) {
                case let (x?, y?): return x < y
                case (_?, nil): return true
                case (nil, _?): return false
                default:
                    let order = WeekItem.Kind.allCases
                    return (order.firstIndex(of: a.kind) ?? 0, a.title) < (order.firstIndex(of: b.kind) ?? 0, b.title)
                }
            }
        }
        return WeekPlan(days: days)
    }
}
