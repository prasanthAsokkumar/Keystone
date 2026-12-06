// The desktop widget's views (S-064): open tasks, bills to pay and the next appointments. Compiled into the app,
// so snapshots can draw them, and into the widget extension with Widget/WidgetMain.swift (build.sh). They use only
// SwiftUI, WidgetKit and KeystoneKit/WidgetData.swift, which the extension compiles in as well.

import SwiftUI
import WidgetKit
#if canImport(KeystoneKit)
import KeystoneKit
#endif

/// The widget's spacing. The extension can't see the app's tokens, so these mirror `Space` (4 pt grid).
enum WidgetSpace {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
}

struct WidgetSectionHeader: View {
    let symbol: String
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: WidgetSpace.xs) {
            Image(systemName: symbol).foregroundStyle(.tint).font(.caption.weight(.semibold)).widgetAccentable()
            Text(title).font(.caption.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 2)
            Text("\(count)").font(.caption.weight(.bold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

struct WidgetItemRow: View {
    let item: WidgetItem
    let data: WidgetData
    let now: Date
    var isAppointment = false
    var showDetail = true
    /// Narrow columns (the medium widget): the date goes under the title.
    var twoLines = false

    var body: some View {
        let moment = WidgetMoment.of(item, in: data, now: now, isAppointment: isAppointment)
        if twoLines {
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title).font(.caption).lineLimit(1)
                if let moment { momentText(moment) }
            }
        } else {
            HStack(spacing: WidgetSpace.xs) {
                Text(item.title).font(.caption).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: WidgetSpace.xs)
                if showDetail, let detail = item.detail, !isAppointment {
                    Text(detail).font(.caption2.weight(.medium)).monospacedDigit().lineLimit(1)
                }
                if let moment { momentText(moment).fixedSize() }
            }
        }
    }

    /// Red when overdue, orange today or tomorrow: always with the word, never colour alone.
    private func momentText(_ moment: WidgetMoment) -> some View {
        Text(moment.text)
            .font(.caption2)
            .foregroundStyle(moment.isOverdue ? Color.red : moment.isSoon ? Color.orange : Color.secondary)
            .lineLimit(1)
    }
}

struct WidgetSectionView: View {
    let symbol: String
    let titleKey: String
    let emptyKey: String
    let section: WidgetSection
    let data: WidgetData
    let now: Date
    let maxItems: Int
    var isAppointment = false
    var showDetail = true
    var twoLines = false

    var body: some View {
        VStack(alignment: .leading, spacing: WidgetSpace.xs) {
            WidgetSectionHeader(symbol: symbol, title: data.label(titleKey), count: section.count)
            if let total = section.total, section.count > 0 {
                Text(total).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            if section.count == 0 {
                Text(data.label(emptyKey)).font(.caption2).foregroundStyle(.secondary)
            } else if data.detailsHidden {
                if section.overdue > 0 {
                    Text("\(section.overdue) \(data.label("overdue"))").font(.caption2).foregroundStyle(.red)
                }
            } else {
                ForEach(Array(section.items.prefix(maxItems).enumerated()), id: \.offset) { _, item in
                    WidgetItemRow(item: item, data: data, now: now, isAppointment: isAppointment, showDetail: showDetail, twoLines: twoLines)
                }
                if section.count > maxItems {
                    Text(data.label("more").replacingOccurrences(of: "{0}", with: "\(section.count - maxItems)"))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One line per kind in the small widget: the count and the most pressing item.
struct WidgetSmallLine: View {
    let symbol: String
    let title: String
    let count: Int
    let note: String?
    let noteIsUrgent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: WidgetSpace.xs) {
                Image(systemName: symbol).foregroundStyle(.tint).font(.caption.weight(.semibold)).frame(width: 16).widgetAccentable()
                Text(title).font(.caption).lineLimit(1)
                Spacer(minLength: 2)
                Text("\(count)").font(.callout.weight(.bold)).monospacedDigit()
            }
            if let note {
                Text(note).font(.caption2).foregroundStyle(noteIsUrgent ? Color.red : Color.secondary).lineLimit(1)
                    .padding(.leading, 20)
            }
        }
    }
}

/// The widget for one size. Without a summary yet it asks to open Keystone once.
struct KeystoneWidgetView: View {
    let data: WidgetData?
    let now: Date
    let family: WidgetFamily

    var body: some View {
        if let data {
            content(data)
        } else {
            VStack(alignment: .leading, spacing: WidgetSpace.xs) {
                Text("Keystone").font(.headline)
                Text("Open Keystone once to show your tasks, bills and appointments here.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// "CHF 1'270", and how many are overdue when any are, so the red always comes with a word.
    private func billsNote(_ d: WidgetData) -> String? {
        guard d.bills.count > 0 else { return nil }
        let overdue = d.bills.overdue > 0 ? "\(d.bills.overdue) \(d.label("overdue"))" : nil
        return [d.bills.total, overdue].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder private func content(_ d: WidgetData) -> some View {
        switch family {
        case .systemSmall:
            VStack(alignment: .leading, spacing: WidgetSpace.sm) {
                WidgetSmallLine(symbol: "checklist", title: d.label("tasks"), count: d.tasks.count,
                                note: d.tasks.overdue > 0 ? "\(d.tasks.overdue) \(d.label("overdue"))" : nil, noteIsUrgent: true)
                WidgetSmallLine(symbol: "doc.text", title: d.label("bills"), count: d.bills.count,
                                note: billsNote(d), noteIsUrgent: d.bills.overdue > 0)
                WidgetSmallLine(symbol: "calendar", title: d.label("appointments"), count: d.appointments.count,
                                note: d.appointments.items.first.map { item in
                                    let moment = WidgetMoment.of(item, in: d, now: now, isAppointment: true)?.text ?? ""
                                    return d.detailsHidden ? moment : "\(item.title) · \(moment)"
                                },
                                noteIsUrgent: false)
                Spacer(minLength: 0)
            }
        case .systemMedium:
            HStack(alignment: .top, spacing: WidgetSpace.md) {
                WidgetSectionView(symbol: "checklist", titleKey: "tasks", emptyKey: "noTasks", section: d.tasks, data: d, now: now,
                                  maxItems: 2, twoLines: true)
                WidgetSectionView(symbol: "doc.text", titleKey: "billsShort", emptyKey: "noBills", section: d.bills, data: d, now: now,
                                  maxItems: 2, showDetail: false, twoLines: true)
                WidgetSectionView(symbol: "calendar", titleKey: "appointmentsShort", emptyKey: "noAppointments", section: d.appointments,
                                  data: d, now: now, maxItems: 2, isAppointment: true, twoLines: true)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        default:
            VStack(alignment: .leading, spacing: WidgetSpace.md) {
                WidgetSectionView(symbol: "checklist", titleKey: "tasks", emptyKey: "noTasks", section: d.tasks, data: d, now: now, maxItems: 4)
                Divider()
                WidgetSectionView(symbol: "doc.text", titleKey: "bills", emptyKey: "noBills", section: d.bills, data: d, now: now, maxItems: 4)
                Divider()
                WidgetSectionView(symbol: "calendar", titleKey: "appointments", emptyKey: "noAppointments", section: d.appointments,
                                  data: d, now: now, maxItems: 4, isAppointment: true)
                if d.detailsHidden {
                    Text(d.label("hidden")).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }
}
