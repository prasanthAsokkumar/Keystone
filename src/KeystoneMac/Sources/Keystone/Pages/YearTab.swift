import Charts
import SwiftData
import SwiftUI
import KeystoneKit

/// Transactions ▸ Year: a financial year's income and spending month by month, and where the money goes (S-033).
struct YearTab: View {
    @Environment(AppModel.self) private var model
    @Query private var entries: [Entry]

    var body: some View {
        let report = model.yearReport()
        if report.occurrences.isEmpty {
            ContentUnavailableView {
                Label("No Entries in \(model.yearLabel(report))", systemImage: "chart.bar")
            } description: {
                Text("Income and spending of the year show here month by month.")
            } actions: {
                Button("New Entry") { model.newEntry() }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    // Three figures that belong together: one row across the page, not the adaptive grid.
                    HStack(alignment: .top, spacing: Space.md) {
                        Tile(title: "Income", value: Money.text(report.income), negative: false, action: nil) {
                            Text("\(Formats.monthYear(report.start)) – \(Formats.monthYear(report.end))")
                        }
                        Tile(title: "Expenses", value: Money.text(report.expenses), negative: false, action: nil) {
                            if report.planned > 0 { Text("Includes \(Money.text(report.planned)) planned after today") }
                        }
                        Tile(title: "Net for the Year", value: Money.signed(report.net), negative: report.net < 0, action: nil) {
                            Text("Income minus expenses")
                        }
                    }
                    .gridProbe("tiles", area: "year")
                    HStack(alignment: .top, spacing: Space.lg) {
                        DashboardCard("Month by Month") {
                            MonthChart(months: report.months)
                                .frame(height: Layout.chartHeight)
                        }
                        .gridProbe("months", area: "year")
                        CategoriesCard(report: report)
                            .gridProbe("categories", area: "year-aside")
                            .frame(width: Layout.asideWidth)
                            .gridArea("year-aside", inset: 0)
                    }
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("year")
            }
        }
    }
}

struct MonthChart: View {
    let months: [YearReport.Month]

    private struct Bar: Identifiable {
        let id = UUID()
        let month: Date
        let group: String
        let kind: String
        let amount: Double
    }

    private var bars: [Bar] {
        months.flatMap { month -> [Bar] in
            let date = month.start.date()
            return [Bar(month: date, group: "in", kind: String(localized: "Income"), amount: month.income.double),
                    Bar(month: date, group: "out", kind: String(localized: "Expenses"), amount: month.expenses.double),
                    Bar(month: date, group: "out", kind: String(localized: "Planned"), amount: month.planned.double)]
        }
    }

    var body: some View {
        Chart(bars) { bar in
            BarMark(x: .value("Month", bar.month, unit: .month), y: .value("Amount", bar.amount))
                .foregroundStyle(by: .value("Kind", bar.kind))
                .position(by: .value("Group", bar.group)) // grid: ok, groups the bars, not a layout offset
        }
        .chartForegroundStyleScale([String(localized: "Income"): Tone.income,
                                    String(localized: "Expenses"): Tone.negative,
                                    String(localized: "Planned"): Tone.negative.opacity(0.35)])
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel { if let number = value.as(Double.self) { Text(Money.text(Decimal(number))) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated), centered: true)
            }
        }
        .chartLegend(position: .top, alignment: .trailing)
        .accessibilityLabel("Income and expenses month by month")
    }
}

/// Spending per category, biggest first, with its share of all spending.
struct CategoriesCard: View {
    @Environment(AppModel.self) private var model
    let report: YearReport
    @State private var pointed: String?

    var body: some View {
        let split = SpendingSplit(report.categories, ranking: model.spendingRanking())
        let items = SpendingItems(records: model.ledger().records, from: report.start, to: report.end)
        DashboardCard("Where the Money Goes") {
            if !split.slices.isEmpty {
                SpendingPie(split: split, pointed: $pointed, label: "Expenses") { items.of($0) }
                    .frame(height: Layout.chartHeight)
                    .frame(maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: Space.md) {
                ForEach(report.categories) { category in
                    SpendingButton(title: category.title, amount: category.amount, items: { [items.of(category)] }) {
                        VStack(alignment: .leading, spacing: Space.xs) {
                            HStack {
                                Swatch(color: split.slices.first { $0.name == category.name }?.color)
                                Text(category.title)
                                    .lineLimit(1)
                                Spacer()
                                Text(Money.text(category.amount)).monospacedDigit()
                                Text(category.share.formatted(.percent.precision(.fractionLength(0))))
                                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                                    .frame(width: Layout.yearLabelWidth, alignment: .trailing)
                            }
                            ProgressView(value: category.share)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
    }
}

/// The one-page PDF summary: drawn in light mode at A4 size, whatever the app's look.
struct YearSummaryPage: View {
    let report: YearReport
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("Keystone · \(label)").font(.title2.weight(.semibold))
                Text("\(Formats.date(report.start)) – \(Formats.date(report.end))").foregroundStyle(.secondary)
            }
            HStack(spacing: Space.lg) {
                figure("Income", Money.text(report.income))
                figure("Expenses", Money.text(report.expenses))
                figure("Net for the Year", Money.signed(report.net))
            }
            MonthChart(months: report.months).frame(height: Layout.chartHeight)
            Text("Where the Money Goes").font(.headline)
            VStack(spacing: Space.xs) {
                ForEach(report.categories.prefix(14)) { category in
                    HStack {
                        Text(category.title)
                        Spacer()
                        Text(Money.text(category.amount)).monospacedDigit()
                        Text(category.share.formatted(.percent.precision(.fractionLength(0))))
                            .foregroundStyle(.secondary).monospacedDigit()
                            .frame(width: Layout.yearLabelWidth, alignment: .trailing)
                    }
                    .font(.callout)
                }
            }
            Spacer(minLength: 0)
            Text("Made with Keystone on \(Formats.date(.today)). Planned spending after today is included.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(Space.xxl)
        .environment(\.colorScheme, .light)
        .background(.white) // paper
    }

    private func figure(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
