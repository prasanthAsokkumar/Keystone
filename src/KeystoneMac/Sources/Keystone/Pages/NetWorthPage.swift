import Charts
import SwiftData
import SwiftUI
import KeystoneKit

/// Net Worth: today's net worth, what it is made of, and the last two years (S-026).
struct NetWorthPage: View {
    var body: some View {
        NetWorthContent().navigationTitle("Net Worth")
    }
}

private struct NetWorthContent: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let _ = model.dataVersion // redraws after every save
        let series = model.netWorthSeries()
        // Nothing to add up yet: say what makes a net worth instead of showing zeros (S-056).
        if !model.hasNetWorth {
            ContentUnavailableView {
                Label("No Net Worth Yet", systemImage: "chart.line.uptrend.xyaxis")
            } description: {
                Text("Net worth appears once there are accounts, assets or debts.")
            } actions: {
                Button("Add Your First Account") { model.newAccount() }
            }
        } else if let now = series.last {
            let yearAgo = series.count > 12 ? series[series.count - 13] : series.first!
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    DashboardCard("Net Worth") {
                        VStack(alignment: .leading, spacing: Space.xs) {
                            Text(Money.text(now.total))
                                .font(.largeTitle.weight(.semibold).monospacedDigit())
                                .foregroundStyle(now.total < 0 ? Tone.negative : .primary)
                            Text("\(Money.signed(now.total - yearAgo.total)) in 12 months")
                                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Divider()
                        VStack(spacing: 0) {
                            part("Cash", "In your accounts today", now.cash, symbol: "banknote") { model.sidebar = .transactions }
                            Divider()
                            part("Retirement Savings", "Latest statements", now.retirement, symbol: "shield.lefthalf.filled") { model.show(.pensionAccounts) }
                            Divider()
                            part("Assets", "Latest values", now.assets, symbol: "chart.pie") { model.sidebar = .assets }
                            Divider()
                            part("Debts", "Still owed", -now.debts, symbol: "creditcard") { model.sidebar = .debts }
                        }
                    }
                    .gridProbe("summary", area: "netWorth")
                    DashboardCard("The Last Two Years") {
                        NetWorthChart(series: series)
                            .frame(height: Layout.chartHeight)
                        GuideNote("Cash + retirement savings + assets − debts, at each month end. Retirement savings change when a yearly letter is added.")
                    }
                    .gridProbe("chart", area: "netWorth")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("netWorth")
            }
        }
    }
}

extension NetWorthContent {
    /// One part of net worth; double-click goes to where it comes from.
    private func part(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ value: Decimal, symbol: String,
                      open: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title).font(.body.weight(.medium))
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Money.text(value)).monospacedDigit().foregroundStyle(value < 0 ? Tone.negative : .primary)
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2, perform: open)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Show", open)
    }
}

private struct NetWorthChart: View {
    let series: [NetWorthPoint]

    var body: some View {
        Chart(series, id: \.date) { point in
            AreaMark(x: .value("Month", point.date.date()), y: .value("Net worth", point.total.double))
                .foregroundStyle(Palette.accent.opacity(0.12))
            LineMark(x: .value("Month", point.date.date()), y: .value("Net worth", point.total.double))
                .foregroundStyle(Palette.accent)
                .interpolationMethod(.linear)
        }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel { if let number = value.as(Double.self) { Text(Money.text(Decimal(number))) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .month, count: 3)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits))
            }
        }
        .accessibilityLabel("Net worth over the last two years")
        .accessibilityValue("From \(Money.text(series.first?.total ?? 0)) to \(Money.text(series.last?.total ?? 0))")
    }
}
