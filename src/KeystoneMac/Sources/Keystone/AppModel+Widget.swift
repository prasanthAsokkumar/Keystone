import Foundation
import KeystoneKit
import WidgetKit

/// The desktop widget (S-064): Keystone writes "widget.json" next to its database whenever reminders are planned
/// (after every save), and the widget reads it. Titles stay out of it while the app lock is on, amounts too while
/// people sign in: everyone at this Mac sees the desktop.
extension AppModel {
    /// How far ahead appointments are shown.
    static let widgetDays = 14
    /// Sorts things without a date last.
    private static let never = Day(9999, 12, 31)

    func widgetData(now: Date = .now) -> WidgetData {
        // Built in small typed steps: as one expression it took the type checker minutes.
        let today = Day(now)
        let hidden: Bool = isLockOn
        let language: String = Bundle.main.preferredLocalizations.first?.hasPrefix("de") == true ? "de" : "en"
        return WidgetData(updatedAt: WidgetDates.text(now, time: true), language: language, detailsHidden: hidden,
                          labels: Self.widgetLabels(), tasks: widgetTasks(today: today, hidden: hidden),
                          bills: widgetBills(today: today, hidden: hidden), appointments: widgetAppointments(now: now, hidden: hidden))
    }

    private func widgetTasks(today: Day, hidden: Bool) -> WidgetSection {
        let open: [TaskItem] = fetch(TaskItem.self).filter { $0.completedOn == nil }
        let tasks: [TaskItem] = open.sorted { a, b in
            let x: Day = a.due ?? Self.never, y: Day = b.due ?? Self.never
            return x == y ? a.createdAt < b.createdAt : x < y
        }
        let overdue: Int = tasks.filter { ($0.due ?? today) < today }.count
        var items: [WidgetItem] = []
        for task in tasks.prefix(4) {
            let date: String? = task.due.map { WidgetDates.text($0.date()) }
            items.append(WidgetItem(title: hidden ? "" : task.title, date: date))
        }
        return WidgetSection(count: tasks.count, overdue: overdue, items: items)
    }

    private func widgetBills(today: Day, hidden: Bool) -> WidgetSection {
        let open: [Document] = fetch(Document.self).filter(\.isOpenBill)
        let bills: [Document] = open.sorted { a, b in (a.nextDueDate ?? Self.never) < (b.nextDueDate ?? Self.never) }
        let overdue: Int = bills.filter { ($0.nextDueDate ?? today) < today }.count
        var total: Decimal = 0
        for bill in bills { total += bill.amountLeft }
        var items: [WidgetItem] = []
        for bill in bills.prefix(4) {
            let name: String = bill.sender.isEmpty ? bill.title : bill.sender
            let date: String? = bill.nextDueDate.map { WidgetDates.text($0.date()) }
            items.append(WidgetItem(title: hidden ? "" : name, detail: settings.signInsOn ? nil : Money.text(bill.amountLeft), date: date))
        }
        return WidgetSection(count: bills.count, overdue: overdue, total: bills.isEmpty || settings.signInsOn ? nil : Money.text(total), items: items)
    }

    private func widgetAppointments(now: Date, hidden: Bool) -> WidgetSection {
        let calendar = Calendar.current
        let until: Date = calendar.date(byAdding: .day, value: Self.widgetDays, to: calendar.startOfDay(for: now)) ?? now
        let coming: [Appointment] = fetch(Appointment.self).filter { $0.end >= now && $0.start < until }
        let appointments: [Appointment] = coming.sorted { $0.start < $1.start }
        var items: [WidgetItem] = []
        for appointment in appointments.prefix(4) {
            let start: String? = appointment.isAllDay ? nil : WidgetDates.text(appointment.start, time: true)
            items.append(WidgetItem(title: hidden ? "" : appointment.title, date: WidgetDates.text(appointment.start),
                                    start: start, allDay: appointment.isAllDay))
        }
        return WidgetSection(count: appointments.count, overdue: 0, items: items)
    }

    /// The widget's words, in the app's language. A list the translation test can't see: their German is added by hand.
    static func widgetLabels() -> [String: String] {
        [
            "tasks": String(localized: "Tasks"), "bills": String(localized: "Bills to Pay"), "billsShort": String(localized: "Bills"),
            "appointments": String(localized: "Appointments"), "appointmentsShort": String(localized: "Agenda"),
            "noTasks": String(localized: "Nothing to do"), "noBills": String(localized: "No bills to pay"),
            "noAppointments": String(localized: "Nothing planned"), "today": String(localized: "Today"),
            "tomorrow": String(localized: "Tomorrow"), "overdue": String(localized: "Overdue"), "allDay": String(localized: "All day"),
            "more": String(localized: "+{0} more"), "hidden": String(localized: "Titles are hidden while the app lock is on."),
        ]
    }

    /// Where the summary goes: next to the database (in /tmp for test and snapshot stores, never the real folder).
    var widgetFile: URL { Store.url.deletingLastPathComponent().appending(path: "widget.json") }

    /// Writes the summary when it changed and asks the widget to read it again.
    func writeWidget() {
        let data = widgetData()
        var compare = data
        compare.updatedAt = ""
        if let old = try? Data(contentsOf: widgetFile), var previous = try? JSONDecoder().decode(WidgetData.self, from: old) {
            previous.updatedAt = ""
            if previous == compare { return }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let json = try? encoder.encode(data) else { return }
        try? json.write(to: widgetFile, options: .atomic)
        if !Store.isOverridden { WidgetCenter.shared.reloadAllTimelines() }
    }
}
