import Foundation

/// When an appointment is (S-043): timed from start to end, or all day from its first to its last day.
public struct AppointmentTime: Sendable, Equatable {
    /// For an all-day appointment, midnight of its first day.
    public var start: Date
    /// For an all-day appointment, midnight of its last day.
    public var end: Date
    public var isAllDay: Bool

    public init(start: Date, end: Date, isAllDay: Bool) {
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
    }

    /// The first moment after it: the end, or the day after the last day for an all-day one.
    public func endsAt(calendar: Calendar = .current) -> Date {
        guard isAllDay else { return end }
        let lastDay = calendar.startOfDay(for: end)
        return calendar.date(byAdding: .day, value: 1, to: lastDay) ?? end
    }

    public func hasPassed(now: Date, calendar: Calendar = .current) -> Bool { endsAt(calendar: calendar) <= now }

    /// Whether any part of it falls on the day.
    public func isOn(_ day: Day, calendar: Calendar = .current) -> Bool {
        let dayStart = day.date(calendar: calendar)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return false }
        return start < dayEnd && endsAt(calendar: calendar) > dayStart
    }

    /// When to be reminded; an all-day appointment counts from `allDayHour` on its first day.
    public func remindAt(minutesBefore: Int?, allDayHour: Int = 8, calendar: Calendar = .current) -> Date? {
        guard let minutesBefore else { return nil }
        let base = isAllDay ? calendar.date(bySettingHour: allDayHour, minute: 0, second: 0, of: start) ?? start : start
        return base.addingTimeInterval(-Double(minutesBefore) * 60)
    }
}

/// How long before an appointment to be reminded.
public enum ReminderLead: Int, CaseIterable, Identifiable, Sendable {
    case none = -1, atStart = 0, fifteenMinutes = 15, oneHour = 60, oneDay = 1440, twoDays = 2880

    public var id: Int { rawValue }
    public var minutes: Int? { self == .none ? nil : rawValue }

    public init(minutes: Int?) { self = minutes.flatMap(ReminderLead.init(rawValue:)) ?? (minutes == nil ? .none : .oneHour) }
}
