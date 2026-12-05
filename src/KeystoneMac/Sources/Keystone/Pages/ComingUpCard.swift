import Charts
import SwiftData
import SwiftUI
import KeystoneKit

/// "Coming Up" on the Overview (S-040): the next three weeks, day by day, with what the money does.
struct ComingUpCard: View {
    @Environment(AppModel.self) private var model
    // Read so the card redraws when any of its sources change.
    @Query private var entries: [Entry]
    @Query private var appointments: [Appointment]
    @Query private var documents: [Document]
    @Query private var policies: [InsurancePolicy]
    @Query private var contracts: [Contract]
    @Query private var dates: [ImportantDate]

    var body: some View {
        let _ = (entries.count, appointments.count, documents.count, policies.count, contracts.count, dates.count)
        let items = model.comingUp()
        let days = Dictionary(grouping: items, by: \.day).sorted { $0.key < $1.key }
        DashboardCard("Coming Up") {
            Text(summary(items)).foregroundStyle(.secondary)
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: Space.md) {
                    ForEach(days, id: \.key) { day, items in
                        VStack(alignment: .leading, spacing: Space.xs) {
                            Text(day.date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                                ComingUpRow(item: item)
                            }
                        }
                    }
                }
            }
        }
    }

    private func summary(_ items: [ComingUpItem]) -> String {
        if items.isEmpty { return String(localized: "Nothing in the next 3 weeks.") }
        let totals = ComingUp.totals(items)
        return String(localized: "Next 3 weeks: \(Money.signed(totals.income)) in, \(Money.text(totals.spending)) out")
    }
}

private struct ComingUpRow: View {
    let item: ComingUpItem

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: item.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: 0) {
                if let time = item.time {
                    Text("\(Text(time).foregroundStyle(.secondary).monospacedDigit())  \(item.title)").lineLimit(1)
                } else {
                    Text(item.title).lineLimit(1)
                }
                if !item.detail.isEmpty {
                    Text(item.detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: Space.md)
            if let amount = item.amount {
                Text(Money.signed(amount))
                    .monospacedDigit()
                    .foregroundStyle(amount > 0 ? Tone.income : .primary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension ComingUpItem.Kind {
    var symbol: String {
        switch self {
        case .payment: "banknote"
        case .appointment: "calendar"
        case .bill: "doc.text"
        case .deadline: "bell"
        case .date: "calendar.badge.clock"
        }
    }
}

/// Cash at each month end for the past year, then where it is heading (S-040).
struct CashChartCard: View {
    let summary: RunwaySummary

    private struct Point: Identifiable {
        let date: Date
        let balance: Double
        let series: String
        var id: String { "\(series)-\(date.timeIntervalSince1970)" }
    }

    var body: some View {
        let history = summary.history.map { Point(date: $0.date.date(), balance: $0.balance.double, series: "history") }
        // The projection starts where the history ends, so the two lines meet.
        let projection = summary.projection.map { Point(date: $0.date.date(), balance: $0.balance.double, series: "projection") }
        DashboardCard("Cash") {
            Chart(history + projection) { point in
                LineMark(x: .value("Month", point.date), y: .value("Cash", point.balance), series: .value("Line", point.series))
                    .foregroundStyle(point.series == "history" ? Palette.accent : Palette.accent.opacity(0.5))
                    .lineStyle(point.series == "history" ? StrokeStyle(lineWidth: 2) : StrokeStyle(lineWidth: 2, dash: [4, 4]))
                    .interpolationMethod(.linear)
            }
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel { if let number = value.as(Double.self) { Text(Money.text(Decimal(number))) } }
                }
            }
            .chartXAxis {
                AxisMarks(values: quarterTicks(from: history.first?.date, to: projection.last?.date)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits))
                }
            }
            .frame(height: Layout.chartHeight)
            .accessibilityLabel("Cash over time")
            HStack(spacing: Space.lg) {
                Label("Past year", systemImage: "line.diagonal").foregroundStyle(Palette.accentText)
                Label("Where it is heading", systemImage: "line.diagonal").foregroundStyle(Palette.accentText.opacity(0.6))
            }
            .font(.callout)
            GuideNote("The line ahead places repeating entries on their dates and spreads the usual one-time spending over the days.")
        }
    }
}

extension CashChartCard {
    /// Every third month start, ending a month before the last point so its label isn't cut at the chart's edge.
    fileprivate func quarterTicks(from first: Date?, to last: Date?) -> [Date] {
        guard let first, let last else { return [] }
        let calendar = Calendar.current
        let end = calendar.date(byAdding: .month, value: -1, to: last) ?? last
        var tick = calendar.date(from: calendar.dateComponents([.year, .month], from: first)) ?? first
        tick = calendar.date(byAdding: .month, value: 1, to: tick) ?? tick
        var ticks: [Date] = []
        while tick <= end {
            ticks.append(tick)
            tick = calendar.date(byAdding: .month, value: 3, to: tick) ?? end.addingTimeInterval(1)
        }
        return ticks
    }
}
