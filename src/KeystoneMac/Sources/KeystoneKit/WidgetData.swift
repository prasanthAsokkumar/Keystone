import Foundation

// The summary Keystone writes for its desktop widget (S-064), "widget.json" next to the database. This file is also
// compiled into the widget extension itself (build.sh), so it uses nothing else from KeystoneKit.

/// Open tasks, bills to pay and the next appointments, with every text in the app's language. Dates stay raw, so the
/// widget can say Today and Overdue itself on later days.
public struct WidgetData: Codable, Equatable, Sendable {
    public var version = 1
    /// When Keystone wrote it, as "2026-12-06T09:00:00".
    public var updatedAt: String
    /// "en" or "de", for date formats.
    public var language: String
    /// The app lock is on: counts only, no titles.
    public var detailsHidden: Bool
    public var labels: [String: String]
    public var tasks: WidgetSection
    public var bills: WidgetSection
    public var appointments: WidgetSection

    public init(updatedAt: String, language: String, detailsHidden: Bool, labels: [String: String],
                tasks: WidgetSection, bills: WidgetSection, appointments: WidgetSection) {
        self.updatedAt = updatedAt
        self.language = language
        self.detailsHidden = detailsHidden
        self.labels = labels
        self.tasks = tasks
        self.bills = bills
        self.appointments = appointments
    }

    public func label(_ key: String) -> String { labels[key] ?? key }

    /// The label keys the widget reads; Keystone fills each in its language.
    public static let labelKeys = ["tasks", "bills", "billsShort", "appointments", "appointmentsShort", "noTasks", "noBills",
                                   "noAppointments", "today", "tomorrow", "overdue", "allDay", "more", "hidden"]
}

public struct WidgetSection: Codable, Equatable, Sendable {
    public var count: Int
    public var overdue: Int
    /// For bills: what they come to, "CHF 1'270".
    public var total: String?
    /// The first few, soonest first; titles left out while the lock is on.
    public var items: [WidgetItem]

    public init(count: Int, overdue: Int, total: String? = nil, items: [WidgetItem]) {
        self.count = count
        self.overdue = overdue
        self.total = total
        self.items = items
    }
}

public struct WidgetItem: Codable, Equatable, Sendable {
    public var title: String
    /// For bills: the amount.
    public var detail: String?
    /// "2026-12-06".
    public var date: String?
    /// For timed appointments: "2026-12-06T09:00:00".
    public var start: String?
    public var allDay: Bool

    public init(title: String, detail: String? = nil, date: String?, start: String? = nil, allDay: Bool = false) {
        self.title = title
        self.detail = detail
        self.date = date
        self.start = start
        self.allDay = allDay
    }
}

/// "Overdue", "Today", "Tomorrow" or "24 Nov", with the time of a timed appointment.
public struct WidgetMoment: Equatable, Sendable {
    public var text: String
    public var isOverdue: Bool
    public var isSoon: Bool

    public static func of(_ item: WidgetItem, in data: WidgetData, now: Date, isAppointment: Bool = false,
                          calendar: Calendar = .current) -> WidgetMoment? {
        guard let day = WidgetDates.parse(item.date, calendar: calendar) else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: day)).day ?? 0
        let locale = Locale(identifier: data.language == "de" ? "de_CH" : "en_GB")
        var text: String
        switch days {
        case ..<0 where !isAppointment: text = data.label("overdue")
        case 0: text = data.label("today")
        case 1: text = data.label("tomorrow")
        default:
            var style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(locale)
            style.timeZone = calendar.timeZone
            text = day.formatted(style)
        }
        if isAppointment {
            if item.allDay {
                text += " · " + data.label("allDay")
            } else if let start = WidgetDates.parse(item.start, calendar: calendar) {
                let components = calendar.dateComponents([.hour, .minute], from: start)
                text += String(format: " · %02d:%02d", components.hour ?? 0, components.minute ?? 0)
            }
        }
        return WidgetMoment(text: text, isOverdue: days < 0 && !isAppointment, isSoon: days <= 1)
    }
}

/// The widget's dates: "2026-11-24" or "2026-11-24T09:00:00", in local time.
public enum WidgetDates {
    public static func parse(_ text: String?, calendar: Calendar = .current) -> Date? {
        guard let text else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        if text.count >= 19 {
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            return formatter.date(from: String(text.prefix(19)))
        }
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: String(text.prefix(10)))
    }

    public static func text(_ date: Date, time: Bool = false, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = time ? "yyyy-MM-dd'T'HH:mm:ss" : "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// Where Keystone writes the summary and the widget reads it: next to the database.
    public static func file(home: String) -> URL {
        URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/KeystoneMac/widget.json")
    }
}

extension WidgetData {
    /// Shown in the widget gallery before Keystone has written its summary: the made-up Meier household.
    public static let sample = WidgetData(
        updatedAt: "2026-12-06T09:00:00", language: "en", detailsHidden: false,
        labels: ["tasks": "Tasks", "bills": "Bills to Pay", "billsShort": "Bills", "appointments": "Appointments",
                 "appointmentsShort": "Agenda", "noTasks": "Nothing to do", "noBills": "No bills to pay",
                 "noAppointments": "Nothing planned", "today": "Today", "tomorrow": "Tomorrow", "overdue": "Overdue",
                 "allDay": "All day", "more": "+{0} more", "hidden": "Titles are hidden while the app lock is on."],
        tasks: WidgetSection(count: 3, overdue: 1, items: [WidgetItem(title: "Renew passport", date: "2026-12-01"),
                                                           WidgetItem(title: "Send tax return", date: "2026-12-20")]),
        bills: WidgetSection(count: 2, overdue: 0, total: "CHF 1'270",
                             items: [WidgetItem(title: "Helsana", detail: "CHF 1'080", date: "2026-12-10")]),
        appointments: WidgetSection(count: 1, overdue: 0,
                                    items: [WidgetItem(title: "Dentist check-up", date: "2026-12-08", start: "2026-12-08T09:00:00")]))
}
