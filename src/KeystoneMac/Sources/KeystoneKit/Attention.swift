import Foundation

/// What a line of "Needs your attention" is about (S-039). Stored by raw value when hidden, so keep the names.
public enum AttentionKind: String, Sendable, CaseIterable, Codable {
    case bill, inbox, sick, task, appointment, medicine, deadline, followUp, date, warranty
}

/// When each kind of thing starts to need attention. Pure rules, so they can be tested without a store.
public enum AttentionWindow {
    /// Bills due this close count, and tasks are due when their day has come.
    public static let billDays = 7
    /// Notice deadlines show this many days ahead; under `urgentNoticeDays` they turn red.
    public static let noticeDays = 60
    public static let urgentNoticeDays = 14
    /// Last chance to claim on a warranty.
    public static let warrantyDays = 30
    /// A repeat prescription ending this soon needs a doctor's visit.
    public static let prescriptionDays = 14

    public enum BillState: Equatable, Sendable { case overdue, thisWeek }

    public static func bill(due: Day, today: Day) -> BillState? {
        if due < today { return .overdue }
        return due.dayNumber - today.dayNumber <= billDays ? .thisWeek : nil
    }

    public static func task(due: Day?, today: Day) -> Bool { due.map { $0 <= today } ?? false }

    public static func notice(cancelBy: Day, today: Day) -> Bool {
        cancelBy >= today && cancelBy.dayNumber - today.dayNumber <= noticeDays
    }

    /// An important date shows inside its own lead time.
    public static func date(next: Day, leadDays: Int, today: Day) -> Bool {
        next >= today && next.dayNumber - today.dayNumber <= leadDays
    }

    public static func warranty(until: Day, today: Day) -> Bool {
        until >= today && until.dayNumber - today.dayNumber <= warrantyDays
    }

    public enum MedicineAlert: Equatable, Sendable {
        case runsOut(Day)
        case prescriptionEnds(Day)
    }

    /// Running out wins over the prescription: it is the sooner trip to the pharmacy.
    public static func medicine(runsOut: Day?, prescriptionUntil: Day?, today: Day) -> MedicineAlert? {
        if let runsOut, runsOut.dayNumber - today.dayNumber <= MedicineSupply.alertDays { return .runsOut(runsOut) }
        if let until = prescriptionUntil, until >= today, until.dayNumber - today.dayNumber <= prescriptionDays {
            return .prescriptionEnds(until)
        }
        return nil
    }
}

/// One line of "Needs your attention", with where "Open" goes.
public struct AttentionItem<Target> {
    public var kind: AttentionKind
    public var title: String
    public var detail: String
    /// Overdue or close: shown in red and sorted first.
    public var isUrgent: Bool
    public var target: Target

    public init(kind: AttentionKind, title: String, detail: String, isUrgent: Bool, target: Target) {
        self.kind = kind
        self.title = title
        self.detail = detail
        self.isUrgent = isUrgent
        self.target = target
    }

    /// Leaves out the hidden kinds; urgent lines first, then in kind order (bills, sick, tasks… warranties).
    public static func arrange(_ items: [AttentionItem], hidden: Set<AttentionKind>) -> [AttentionItem] {
        let order = AttentionKind.allCases
        return items.enumerated()
            .filter { !hidden.contains($0.element.kind) }
            .sorted { a, b in
                if a.element.isUrgent != b.element.isUrgent { return a.element.isUrgent }
                let ka = order.firstIndex(of: a.element.kind)!, kb = order.firstIndex(of: b.element.kind)!
                return ka != kb ? ka < kb : a.offset < b.offset
            }
            .map(\.element)
    }
}
