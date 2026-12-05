import SwiftData
import SwiftUI
import KeystoneKit

/// "This Week" on the Overview (S-038): seven day tiles from today, overdue things on today.
struct WeekCard: View {
    @Environment(AppModel.self) private var model
    // Read so the card redraws when any of its sources change.
    @Query private var appointments: [Appointment]
    @Query private var tasks: [TaskItem]
    @Query private var documents: [Document]
    @Query private var entries: [Entry]
    @Query private var medicines: [Medicine]

    var body: some View {
        let _ = (appointments.count, tasks.count, documents.count, entries.count, medicines.count)
        let today = Day.today
        let plan = model.thisWeek(today: today)
        DashboardCard("This Week") {
            Text(summary(plan))
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: Space.sm) {
                ForEach(plan.days, id: \.day) { day in
                    DayTile(plan: day, isToday: day.day == today)
                }
            }
        }
    }

    private func summary(_ plan: WeekPlan) -> String {
        if plan.isEmpty { return String(localized: "A quiet week: nothing planned.") }
        let parts = [
            (plan.count([.appointment]), "appointment"), (plan.count([.task]), "task"),
            (plan.count([.bill, .payment]), "payment or bill"), (plan.count([.deadline]), "deadline or date"),
            (plan.count([.medicine]), "medicine running out"),
        ].filter { $0.0 > 0 }
        return parts.map { count, noun in
            switch noun {
            case "appointment": Formats.inflected(AttributedString(localized: "^[\(count) appointment](inflect: true)"))
            case "task": Formats.inflected(AttributedString(localized: "^[\(count) task](inflect: true)"))
            case "payment or bill": count == 1 ? String(localized: "1 payment or bill") : String(localized: "\(count) payments or bills")
            case "deadline or date": count == 1 ? String(localized: "1 deadline or date") : String(localized: "\(count) deadlines or dates")
            default: count == 1 ? String(localized: "1 medicine running out") : String(localized: "\(count) medicines running out")
            }
        }.joined(separator: " · ")
    }
}

private struct DayTile: View {
    let plan: WeekPlan.DayPlan
    let isToday: Bool
    private let shown = 3

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                Text(plan.day.date().formatted(.dateTime.day())).font(.headline).monospacedDigit()
                Text(isToday ? String(localized: "Today") : plan.day.date().formatted(.dateTime.weekday(.abbreviated)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(plan.items.prefix(shown).enumerated()), id: \.offset) { index, item in
                let overdue = isToday && index < plan.overdue
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    Circle().fill(item.kind.color).frame(width: Layout.dotSize, height: Layout.dotSize)
                    Text([item.time, item.title].compactMap { $0 }.joined(separator: " "))
                        .lineLimit(1)
                        .foregroundStyle(overdue ? Tone.negative : .primary)
                }
                .font(.caption)
                .help(overdue ? String(localized: "Overdue: \(item.title)") : item.title)
            }
            if plan.items.count > shown {
                Text("+\(plan.items.count - shown) more").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, minHeight: Layout.dayTileHeight, alignment: .topLeading)
        .background(isToday ? AnyShapeStyle(Palette.accent.opacity(0.12)) : AnyShapeStyle(.quaternary.opacity(0.4)),
                    in: RoundedRectangle(cornerRadius: Radius.sm))
        .accessibilityElement(children: .combine)
    }
}

extension WeekItem.Kind {
    /// One color per kind, always with the title beside it.
    var color: Color {
        switch self {
        case .appointment: .blue
        case .task: .purple
        case .bill, .payment: Tone.income
        case .deadline: .orange
        case .medicine: .pink
        }
    }
}
