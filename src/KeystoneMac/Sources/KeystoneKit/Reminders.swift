import Foundation

/// One notification to schedule (S-045). `Payload` is whatever the app needs to word it.
public struct ReminderSlot<Payload> {
    /// Stable and prefixed (bill-, task-, insurance-, contract-, date-, warranty-, appointment-, pillar3a-, medicine-,
    /// case-), so scheduling again replaces a reminder instead of adding a second one.
    public var id: String
    public var at: Date
    public var kind: ReminderKind
    public var payload: Payload
}

/// What a reminder is for, so the app can word it.
public enum ReminderKind: Equatable, Sendable {
    case billTomorrow, billToday, task
    case notice(daysBefore: Int), contractNotice(daysBefore: Int)
    case dateBefore, dateToday, warranty, appointment
    case medicineRefill, prescription
    case pillar3aMonthEnd, pillar3aDecember
    case caseFollowUp, deductibleCheck
}

/// When each thing is reminded. Pure rules; the app words and schedules them.
public enum Reminders {
    /// macOS keeps 64 pending notifications per app; a few stay free for the system.
    public static let maxPending = 60
    public static let noticeDaysBefore = [30, 7]
    public static let medicineRefillDays = 5
    public static let prescriptionDays = 14
    public static let warrantyDays = 30
    public static let pillar3aDecemberDays = [1, 20]
    public static let pillar3aMonthEndDaysBefore = 2

    public static func at(_ day: Day, hour: Int, calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: min(max(hour, 0), 23), minute: 0, second: 0, of: day.date()) ?? day.date()
    }

    private static func stamp(_ day: Day) -> String { String(format: "%04d%02d%02d", day.year, day.month, day.day) }

    public static func bill<P>(_ key: String, due: Day, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        [ReminderSlot(id: "bill-\(key)-before", at: at(due.adding(days: -1), hour: hour), kind: .billTomorrow, payload: payload),
         ReminderSlot(id: "bill-\(key)-due", at: at(due, hour: hour), kind: .billToday, payload: payload)]
    }

    public static func task<P>(_ key: String, due: Day, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        [ReminderSlot(id: "task-\(key)", at: at(due, hour: hour), kind: .task, payload: payload)]
    }

    /// 30 and 7 days before the last day to cancel; `isContract` picks the contract- prefix over insurance-.
    public static func notice<P>(_ key: String, cancelBy: Day, isContract: Bool, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        noticeDaysBefore.map { days in
            ReminderSlot(id: "\(isContract ? "contract" : "insurance")-\(key)-\(stamp(cancelBy))-\(days)",
                         at: at(cancelBy.adding(days: -days), hour: hour),
                         kind: isContract ? .contractNotice(daysBefore: days) : .notice(daysBefore: days), payload: payload)
        }
    }

    /// In its lead time and on the day.
    public static func date<P>(_ key: String, on day: Day, leadDays: Int, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        var slots = [ReminderSlot(id: "date-\(key)-\(stamp(day))", at: at(day, hour: hour), kind: .dateToday, payload: payload)]
        if leadDays > 0 {
            slots.insert(ReminderSlot(id: "date-\(key)-\(stamp(day))-before", at: at(day.adding(days: -leadDays), hour: hour),
                                      kind: .dateBefore, payload: payload), at: 0)
        }
        return slots
    }

    public static func warranty<P>(_ key: String, until: Day, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        [ReminderSlot(id: "warranty-\(key)", at: at(until.adding(days: -warrantyDays), hour: hour), kind: .warranty, payload: payload)]
    }

    /// At the appointment's own reminder time, not the daily hour.
    public static func appointment<P>(_ key: String, remindAt: Date, _ payload: P) -> [ReminderSlot<P>] {
        let minute = Int(remindAt.timeIntervalSinceReferenceDate / 60)
        return [ReminderSlot(id: "appointment-\(key)-\(minute)", at: remindAt, kind: .appointment, payload: payload)]
    }

    public static func medicine<P>(_ key: String, runsOut: Day?, prescriptionUntil: Day?, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        var slots: [ReminderSlot<P>] = []
        if let runsOut {
            slots.append(ReminderSlot(id: "medicine-\(key)-refill-\(stamp(runsOut))", at: at(runsOut.adding(days: -medicineRefillDays), hour: hour),
                                      kind: .medicineRefill, payload: payload))
        }
        if let until = prescriptionUntil {
            slots.append(ReminderSlot(id: "medicine-\(key)-prescription-\(stamp(until))", at: at(until.adding(days: -prescriptionDays), hour: hour),
                                      kind: .prescription, payload: payload))
        }
        return slots
    }

    /// On the day an answer to a letter is overdue (S-066).
    public static func caseFollowUp<P>(_ key: String, on day: Day, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        [ReminderSlot(id: "case-\(key)-\(stamp(day))", at: at(day, hour: hour), kind: .caseFollowUp, payload: payload)]
    }

    /// Two days before this month's and next month's end (not December's, which has its own), within `year`.
    public static func pillar3aMonthEnd<P>(today: Day, year: Int, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        [today.monthStart, today.monthStart.adding(months: 1)].compactMap { month in
            guard month.year == year, month.month < 12 else { return nil }
            let day = month.adding(months: 1).adding(days: -1 - pillar3aMonthEndDaysBefore)
            return ReminderSlot(id: "pillar3a-month-\(String(format: "%04d-%02d", month.year, month.month))",
                                at: at(day, hour: hour), kind: .pillar3aMonthEnd, payload: payload)
        }
    }

    public static func pillar3aDecember<P>(_ key: String, year: Int, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        pillar3aDecemberDays.map { day in
            ReminderSlot(id: "pillar3a-\(year)-\(key)-\(day)", at: at(Day(year, 12, day), hour: hour), kind: .pillar3aDecember,
                         payload: payload)
        }
    }

    /// 1 October, when next year's health insurance premiums are out (S-085).
    public static func deductibleCheck<P>(year: Int, hour: Int, _ payload: P) -> [ReminderSlot<P>] {
        [ReminderSlot(id: "deductible-\(year)", at: at(Day(year, 10, 1), hour: hour), kind: .deductibleCheck, payload: payload)]
    }

    /// Only what is still ahead, soonest first, at most `maxPending`; a repeated id keeps its first.
    public static func plan<P>(_ slots: [ReminderSlot<P>], now: Date) -> [ReminderSlot<P>] {
        var seen = Set<String>()
        return slots.filter { $0.at > now }
            .sorted { $0.at == $1.at ? $0.id < $1.id : $0.at < $1.at }
            .filter { seen.insert($0.id).inserted }
            .prefix(maxPending).map { $0 }
    }
}
