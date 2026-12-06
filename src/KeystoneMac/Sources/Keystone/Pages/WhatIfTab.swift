import Charts
import SwiftData
import SwiftUI
import KeystoneKit

/// Planning ▸ What If (S-059): try changes against the real entries and compare with today. Nothing here edits an entry.
struct WhatIfTab: View {
    @Environment(AppModel.self) private var model
    // The comparison moves with entries and settings, so the page redraws when they change.
    @Query private var entries: [Entry]
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        let changes = model.scenarioChanges
        let ledger = model.ledger()
        let now = ledger.summary
        let then = changes.isEmpty ? now : ledger.summary(with: changes)
        PageScroll {
            HStack(alignment: .top, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.xl) {
                    TryChangeCard()
                    if !changes.isEmpty { ChangesCard(changes: changes) }
                }
                .frame(width: Layout.asideWidth)
                .gridProbe("form", area: "whatIf")
                VStack(alignment: .leading, spacing: Space.xl) {
                    ComparisonCard(now: now, then: then, changed: !changes.isEmpty)
                    ScenarioChart(now: now, then: then, changed: !changes.isEmpty)
                }
                .gridProbe("results", area: "whatIf-results")
                .gridArea("whatIf-results", inset: 0)
            }
            .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
            .padding(Space.margin)
            .gridArea("whatIf")
        }
    }
}

/// The form for one change. The fields shown follow the kind.
private struct TryChangeCard: View {
    @Environment(AppModel.self) private var model
    @State private var change = TryChangeCard.fresh()

    static func fresh() -> ScenarioChange {
        // The first of next month: most changes start with a new month.
        let today = Day.today
        return ScenarioChange(kind: .share, from: Day(today.year, today.month, 1).adding(months: 1), percent: 80)
    }

    var body: some View {
        DashboardCard("Try a Change") {
            Text("Nothing here changes your entries. The changes are kept until you clear them.")
                .font(.callout).foregroundStyle(.secondary)
            Form {
                Picker("What Changes", selection: $change.kind) {
                    Text("An Entry Runs at a Share").tag(ScenarioChange.Kind.share)
                    Text("An Entry Stops").tag(ScenarioChange.Kind.stop)
                    Text("A New Monthly Amount").tag(ScenarioChange.Kind.addMonthly)
                    Text("A One-Time Amount").tag(ScenarioChange.Kind.addOnce)
                }
                if change.needsEntry {
                    Picker("Entry", selection: $change.entryKey) {
                        Text("Choose a Repeating Entry").tag(String?.none)
                        Divider()
                        ForEach(model.scenarioEntries) { entry in
                            Text(entry.summary).tag(String?.some(entry.uuid.uuidString))
                        }
                    }
                }
                if change.kind == .share {
                    LabeledContent("New Share") {
                        HStack(spacing: Space.xs) {
                            TextField("New Share", value: $change.percent, format: .number)
                                .labelsHidden()
                                .multilineTextAlignment(.trailing)
                                .frame(width: Layout.amountFieldWidth)
                            Text("%").foregroundStyle(.secondary)
                        }
                    }
                }
                if !change.needsEntry {
                    TextField("Description", text: $change.description, prompt: Text("Daycare, a new car…"))
                    Picker("Direction", selection: $change.isIncome) {
                        Text("Expense").tag(false)
                        Text("Income").tag(true)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent(change.kind == .addMonthly ? "A Month" : "Amount") {
                        TextField("Amount", value: $change.amount, format: .number.precision(.fractionLength(0...2)))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: Layout.amountFieldWidth)
                    }
                }
                DatePicker(change.kind == .addOnce ? "On" : "From", selection: from, displayedComponents: .date)
            }
            .formStyle(.columns)
            HStack {
                Spacer()
                Button("Add Change") {
                    model.addScenarioChange(change)
                    let kind = change.kind
                    change = Self.fresh()
                    change.kind = kind
                }
                .buttonStyle(.borderedProminent)
                .disabled(!change.isComplete)
                .help("Add this change to the comparison")
            }
        }
    }

    private var from: Binding<Date> {
        Binding { change.from.date() } set: { change.from = Day($0) }
    }
}

/// The changes being tried, each with a remove button; Clear All starts over.
private struct ChangesCard: View {
    @Environment(AppModel.self) private var model
    let changes: [ScenarioChange]

    var body: some View {
        DashboardCard("Changes") {
            Button("Clear All") { model.clearScenario() }
                .buttonStyle(.link)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(changes.enumerated()), id: \.element.id) { index, change in
                    if index > 0 { Divider() }
                    HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                        Text(model.describe(change))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: Space.sm)
                        Button("Remove", systemImage: "xmark.circle.fill") { model.removeScenarioChange(change.id) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .help("Remove this change")
                    }
                    .padding(.vertical, Space.sm)
                }
            }
        }
    }
}

/// Today's figures next to the ones with the changes.
private struct ComparisonCard: View {
    let now: RunwaySummary
    let then: RunwaySummary
    let changed: Bool

    var body: some View {
        let inAYear = Day.today.adding(months: 12)
        DashboardCard("Compared With Today") {
            Grid(alignment: .leading, horizontalSpacing: Space.lg, verticalSpacing: Space.sm) {
                GridRow {
                    Text("")
                    Text("Now").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    Text("With the Changes").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                }
                .font(.callout)
                Divider()
                row("Money Lasts", lasts(now), lasts(then))
                row("Saving Over 12 Months", saving(now, inAYear), saving(then, inAYear))
                row("Cash in a Year", cash(now, inAYear), cash(then, inAYear))
            }
            .monospacedDigit()
            if !changed {
                Text("Add a change to see how it would move these.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ title: LocalizedStringKey, _ now: String, _ then: String) -> some View {
        GridRow {
            Text(title)
            Text(now)
            Text(then).fontWeight(changed && now != then ? .semibold : .regular)
        }
    }

    private func lasts(_ summary: RunwaySummary) -> String {
        summary.zeroCashDate.map(Formats.date) ?? String(localized: "Indefinitely")
    }

    /// What the cash grows (or shrinks) by until the day: the change a whole year of the scenario makes.
    private func saving(_ summary: RunwaySummary, _ day: Day) -> String {
        summary.projectedCash(on: day).map { Money.signed($0 - summary.currentBalance) } ?? "–"
    }

    private func cash(_ summary: RunwaySummary, _ day: Day) -> String {
        summary.projectedCash(on: day).map { Money.text($0) } ?? "–"
    }
}

/// Cash over time: the past year, where it is heading now, and with the changes (a second line).
private struct ScenarioChart: View {
    let now: RunwaySummary
    let then: RunwaySummary
    let changed: Bool

    private struct Point: Identifiable {
        let date: Date
        let balance: Double
        let series: String
        var id: String { "\(series)-\(date.timeIntervalSince1970)" }
    }

    var body: some View {
        let history = now.history.map { Point(date: $0.date.date(), balance: $0.balance.double, series: "history") }
        let ahead = now.projection.map { Point(date: $0.date.date(), balance: $0.balance.double, series: "now") }
        let withChanges = changed ? then.projection.map { Point(date: $0.date.date(), balance: $0.balance.double, series: "changes") } : []
        DashboardCard("Cash Over Time") {
            Chart(history + ahead + withChanges) { point in
                LineMark(x: .value("Month", point.date), y: .value("Cash", point.balance), series: .value("Line", point.series))
                    .foregroundStyle(by: .value("Line", label(point.series)))
                    .lineStyle(point.series == "history" ? StrokeStyle(lineWidth: 2) : StrokeStyle(lineWidth: 2, dash: [4, 4]))
            }
            .chartForegroundStyleScale(domain: domain, range: range)
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel { if let number = value.as(Double.self) { Text(Money.text(Decimal(number))) } }
                }
            }
            .chartLegend(position: .bottom, alignment: .leading)
            .frame(height: Layout.chartHeight)
            .accessibilityLabel("Cash over time, now and with the changes")
            GuideNote("A guide, not advice. The lines place repeating entries on their dates and spread the usual one-time spending over the days.")
        }
    }

    // Apart from the chart: inline, these took the type checker two seconds.
    private var domain: [String] {
        let lines: [String] = ["history", "now"] + (changed ? ["changes"] : [])
        return lines.map(label)
    }

    private var range: [Color] {
        let colors: [Color] = [Palette.accent, Palette.accent.opacity(0.5)]
        return changed ? colors + [Color.purple] : colors
    }

    private func label(_ series: String) -> String {
        switch series {
        case "history": String(localized: "Past Year")
        case "now": String(localized: "Ahead, Now")
        default: String(localized: "Ahead, With the Changes")
        }
    }
}
