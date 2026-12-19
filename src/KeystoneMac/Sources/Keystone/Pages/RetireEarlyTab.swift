import Charts
import SwiftUI
import KeystoneKit

/// Retirement ▸ Retire Early (S-083): when the household could stop working for good, how each month brings it closer, and what a change
/// would do. Nothing here edits an entry.
struct RetireEarlyTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let _ = model.dataVersion // redraws after every save
        let page = model.earlyRetirement()
        if page.spendingNow <= 0 {
            ContentUnavailableView {
                Label("No Plan Yet", systemImage: "chart.line.uptrend.xyaxis")
            } description: {
                Text("The plan appears once your income and expenses are in Keystone.")
            } actions: {
                Button("Add Expense") { model.newEntry(kind: .expense) }
            }
        } else {
            PageScroll {
                RetireEarlyContent(page: page)
                    .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                    .padding(Space.margin)
                    .gridArea("early")
            }
        }
    }
}

/// The page without its scroll view, so a snapshot can show it whole.
struct RetireEarlyContent: View {
    @Environment(AppModel.self) private var model
    let page: EarlyRetirementPage

    var body: some View {
        let trial = model.earlyTrial
        let tried = trial.isEmpty ? nil : EarlyRetirement.plan(page.input.trying(trial, spendPercent: model.settings.earlySpendPercent))
        VStack(alignment: .leading, spacing: Space.xl) {
            tiles(page)
                .gridProbe("tiles", area: "early")
            ForEach(page.missingBirthDates) { member in
                HStack {
                    Label("The pension savings of \(member.name) are left out until the birth date is known.", systemImage: "exclamationmark.triangle")
                    Button("Add Birth Date") { model.edit(member) }
                }
            }
            SavingsChartCard(page: page, tried: tried)
                .gridProbe("chart", area: "early")
            HStack(alignment: .top, spacing: Space.xl) {
                TryItCard(plan: page.plan, tried: tried)
                    .frame(width: Layout.asideWidth)
                .gridProbe("try", area: "early")
                VStack(alignment: .leading, spacing: Space.xl) {
                    GoalCard(page: page)
                    BasisCard()
                }
                .gridProbe("goal", area: "early", edge: nil)
            }
            MonthsCard(months: page.months)
                .gridProbe("months", area: "early")
            GuideNote("In today’s francs. AHV is as your letters project it; stopping early lowers it. Not counted: the tax on taking out pension savings, and the AHV contributions people without work still pay. A guide, not financial advice.")
        }
    }

    private func tiles(_ page: EarlyRetirementPage) -> some View {
        let plan = page.plan
        let percent = Binding { model.settings.earlySpendPercent } set: { model.settings.earlySpendPercent = $0; model.save() }
        return HStack(alignment: .top, spacing: Space.md) {
            Tile(title: "You Could Stop In", value: plan.date.map(Formats.monthYear) ?? String(localized: "Not at This Pace"), negative: plan.date == nil, action: nil) {
                if let date = plan.date {
                    Text(model.ages(on: date))
                    if plan.waitsForPensions, let target = plan.targetDate {
                        Text("Enough from \(Formats.monthYear(target)), but too much of it is locked until 60")
                    }
                } else {
                    Text("Try below what would change it")
                }
            }
            Tile(title: "Needed to Stop", value: Money.text(plan.target), negative: false, action: nil) {
                Text("For \(Money.text(page.input.spendingPerMonth)) a month")
                Stepper(value: percent, in: 40...150, step: 5) {
                    Text("\(percent.wrappedValue)% of today’s spending")
                }
                .help("Work costs and income tax fall away; travel and health costs may rise")
            }
            Tile(title: "Saved So Far", value: Money.text(plan.total), negative: plan.total < 0, action: nil) {
                ProgressView(value: plan.share)
                    .accessibilityLabel("Share of what is needed")
                Text("\(plan.share.formatted(.percent.precision(.fractionLength(0)))) · \(Money.signed(page.changeInAYear)) in 12 months")
                Text("Locked until 60: \(Money.text(plan.locked))")
                    .help("Pension fund, vested benefits and 3a")
            }
        }
    }
}

/// The past year, the way to what is needed, and the same with the changes being tried.
private struct SavingsChartCard: View {
    let page: EarlyRetirementPage
    let tried: EarlyRetirement.Result?

    private struct Point: Identifiable {
        let date: Date
        let total: Double
        let series: String
        var id: String { "\(series)-\(date.timeIntervalSince1970)" }
    }

    var body: some View {
        DashboardCard("The Way There") {
            Chart {
                ForEach(points) { point in
                    LineMark(x: .value("Month", point.date), y: .value("Savings", point.total), series: .value("Line", point.series))
                        .foregroundStyle(by: .value("Line", label(point.series)))
                        .lineStyle(style(point.series))
                }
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
            .accessibilityLabel("Savings until there is enough to stop")
            .accessibilityValue(page.plan.date.map { String(localized: "Enough in \(Formats.monthYear($0))") } ?? String(localized: "Not at This Pace"))
        }
    }

    private var points: [Point] {
        let dates = [page.plan.date, tried?.date].compactMap { $0 }
        // A year past the later date; 30 years when there is none.
        let end = (dates.max() ?? page.input.today.adding(years: 29)).adding(years: 1)
        func line(_ points: [EarlyRetirement.Point], _ series: String) -> [Point] {
            points.filter { $0.date <= end }.map { Point(date: $0.date.date(), total: $0.total.double, series: series) }
        }
        // Every third month is enough for a line over decades.
        func ahead(_ result: EarlyRetirement.Result) -> [EarlyRetirement.Point] { result.points.enumerated().filter { $0.offset % 3 == 0 }.map(\.element) }
        let needed = ahead(tried ?? page.plan).map { EarlyRetirement.Point(date: $0.date, total: $0.needed) }
        return line(needed, "needed") + line(page.history, "past") + line(ahead(page.plan), "now") + (tried.map { line(ahead($0), "tried") } ?? [])
    }

    private func style(_ series: String) -> StrokeStyle {
        switch series {
        case "needed": StrokeStyle(lineWidth: 1)
        case "past": StrokeStyle(lineWidth: 2)
        default: StrokeStyle(lineWidth: 2, dash: [4, 4])
        }
    }

    private var domain: [String] {
        let lines: [String] = ["needed", "past", "now"] + (tried == nil ? [] : ["tried"])
        return lines.map(label)
    }

    private var range: [Color] {
        let colors: [Color] = [Color.secondary, Palette.accent, Palette.accent.opacity(0.5)]
        return tried == nil ? colors : colors + [Color.purple]
    }

    private func label(_ series: String) -> String {
        switch series {
        case "needed": String(localized: "Needed to Stop")
        case "past": String(localized: "Past Year")
        case "now": String(localized: "Ahead, Now")
        default: String(localized: "Ahead, With the Changes")
        }
    }
}

/// Changes to try, and how far each moves the date.
private struct TryItCard: View {
    @Environment(AppModel.self) private var model
    let plan: EarlyRetirement.Result
    let tried: EarlyRetirement.Result?

    var body: some View {
        @Bindable var model = model
        DashboardCard("Try It") {
            Button("Clear All") { model.earlyTrial = .init() }
                .buttonStyle(.link)
                .disabled(tried == nil)
        } content: {
            Text("Nothing here changes your entries.")
                .font(.callout).foregroundStyle(.secondary)
            StepRow("Spend Less a Month", Money.text(model.earlyTrial.spendLess), value: $model.earlyTrial.spendLess, in: -5_000...10_000, step: 100)
            StepRow("Earn More a Month", Money.text(model.earlyTrial.earnMore), value: $model.earlyTrial.earnMore, in: -10_000...20_000, step: 100)
            StepRow("Return", String(localized: "\(signed(model.earlyTrial.returnChange)) points"), value: $model.earlyTrial.returnChange, in: -3...3, step: 0.5)
            Divider()
            if let tried {
                HStack {
                    Text("You Could Stop In")
                    Spacer()
                    Text(tried.date.map(Formats.monthYear) ?? String(localized: "Not at This Pace")).fontWeight(.semibold)
                }
                HStack {
                    Text("Needed to Stop")
                    Spacer()
                    Text(Money.text(tried.target))
                }
                if let text = difference(tried) { Text(text).foregroundStyle(.secondary) }
            } else {
                Text("Spending less counts twice: you save more, and you need less.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .monospacedDigit()
    }

    private func signed(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))) }

    private func difference(_ tried: EarlyRetirement.Result) -> String? {
        guard let now = plan.date, let then = tried.date, now != then else { return nil }
        return then < now ? String(localized: "\(Span.text(from: then, to: now)) earlier") : String(localized: "\(Span.text(from: now, to: then)) later")
    }
}

/// The year to stop by, and whether today's pace gets there.
private struct GoalCard: View {
    @Environment(AppModel.self) private var model
    let page: EarlyRetirementPage

    var body: some View {
        let year = Binding { model.settings.earlyGoalYear } set: { model.settings.earlyGoalYear = $0; model.save() }
        let thisYear = page.input.today.year
        DashboardCard("Goal") {
            if let goal = model.earlyGoal {
                Button("Remove Goal") { year.wrappedValue = 0 }
                    .buttonStyle(.link)
                    .accessibilityHint("Stop by \(String(goal.year))")
            }
        } content: {
            if let goal = model.earlyGoal {
                StepRow("Stop by the End Of", String(goal.year), value: year, in: thisYear...(thisYear + 60), step: 1)
                status(goal)
            } else {
                Text("Pick a year to see each month whether you’re ahead of it or behind.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Set a Goal") { year.wrappedValue = page.plan.date?.year ?? thisYear + 20 }
            }
        }
    }

    @ViewBuilder private func status(_ goal: Day) -> some View {
        if let date = page.plan.date, date <= goal {
            Label(Day.monthsBetween(date, goal) == 0 ? String(localized: "On course") : String(localized: "On course, \(Span.text(from: date, to: goal)) ahead"), systemImage: "checkmark.circle")
                .foregroundStyle(Tone.income)
        } else {
            VStack(alignment: .leading, spacing: Space.xs) {
                Label(page.plan.date.map { String(localized: "\(Span.text(from: goal, to: $0)) behind") } ?? String(localized: "Not at This Pace"),
                      systemImage: "exclamationmark.circle")
                    .foregroundStyle(Tone.warning)
                if let more = EarlyRetirement.savingNeeded(page.input, by: goal) {
                    Text("Saving \(Money.text(more)) more a month would get you there.")
                        .foregroundStyle(.secondary).monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// The two figures nobody knows, for the household to set.
private struct BasisCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let growth = Binding { model.settings.earlyReturn } set: { model.settings.earlyReturn = $0; model.save() }
        let ahv = Binding { model.settings.earlyCountsAHV } set: { model.settings.earlyCountsAHV = $0; model.save() }
        let taken = Binding { model.settings.earlyWithdrawal } set: { model.settings.earlyWithdrawal = $0; model.save() }
        DashboardCard("What It’s Based On") {
            StepRow("Return a Year, After Inflation", percent(growth.wrappedValue), value: growth, in: -1...8, step: 0.5)
                .help("The average over everything, cash and pension fund too")
            StepRow("Taken Out Each Year", percent(taken.wrappedValue), value: taken, in: 2...6, step: 0.25)
                .help("Lower is safer, above all when the money has to last 40 years or more")
            Toggle("Count AHV From 65", isOn: ahv)
                .help("As your letters project it. Stopping early lowers it")
        }
    }

    private func percent(_ value: Double) -> String { (value / 100).formatted(.percent.precision(.fractionLength(0...2))) }
}

/// What was put aside in each of the last complete months.
private struct MonthsCard: View {
    let months: [EarlyRetirement.MonthSaved]

    var body: some View {
        DashboardCard("Put Aside Each Month") {
            if let rate = EarlyRetirement.rate(months) {
                Text("\(text(rate)) of your income on average").foregroundStyle(.secondary).monospacedDigit()
            }
        } content: {
            if months.isEmpty {
                Text("Appears after the first full month with entries.").font(.callout).foregroundStyle(.secondary)
            } else {
                Chart(months) { month in
                    BarMark(x: .value("Month", Formats.monthYear(month.start)), y: .value("Put Aside", month.saved.double))
                        .foregroundStyle(month.saved < 0 ? Tone.negative : Palette.accent)
                        .annotation(position: month.saved < 0 ? .bottom : .top) {
                            if let rate = month.rate { Text(text(rate)).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                        }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel { if let number = value.as(Double.self) { Text(Money.text(Decimal(number))) } }
                    }
                }
                .frame(height: Layout.chartHeight)
                .accessibilityLabel("Put aside each month")
                GuideNote("Income minus spending. Payments into pillar 3a count as put aside; the pension fund isn’t included.")
            }
        }
    }

    private func text(_ rate: Double) -> String { rate.formatted(.percent.precision(.fractionLength(0))) }
}

/// A name, its value and a stepper at the trailing edge.
private struct StepRow<Value: Strideable>: View {
    let title: LocalizedStringKey
    let text: String
    @Binding var value: Value
    let range: ClosedRange<Value>
    let step: Value.Stride

    init(_ title: LocalizedStringKey, _ text: String, value: Binding<Value>, in range: ClosedRange<Value>, step: Value.Stride) {
        self.title = title
        self.text = text
        _value = value
        self.range = range
        self.step = step
    }

    var body: some View {
        HStack(spacing: Space.sm) {
            Text(title)
            Spacer(minLength: Space.sm)
            Text(text).monospacedDigit().foregroundStyle(.secondary)
            Stepper(title, value: $value, in: range, step: step)
                .labelsHidden()
                .accessibilityValue(text)
        }
    }
}

/// "2 years, 3 months" between two days; at least a month.
enum Span {
    static func text(from start: Day, to end: Day) -> String { text(months: max(1, Day.monthsBetween(start, end))) }

    static func text(months: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.year, .month]
        formatter.zeroFormattingBehavior = .dropAll
        return formatter.string(from: DateComponents(year: months / 12, month: months % 12)) ?? ""
    }
}
