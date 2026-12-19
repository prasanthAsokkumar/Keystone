import Charts
import SwiftUI
import KeystoneKit

/// Where the Money Goes on the Overview (S-086): a pie of what was spent per category, with the amounts beside it.
struct SpendingCard: View {
    @Environment(AppModel.self) private var model
    let ledger: Ledger
    @State var period = SpendingPeriod.year
    @State private var pointed: String?

    var body: some View {
        let days = period.days(today: ledger.today)
        let split = SpendingSplit(SpendingSplit.categories(ledger.records, from: days.from, to: days.to),
                                  ranking: model.spendingRanking(today: ledger.today, ledger: ledger))
        DashboardCard("Where the Money Goes") {
            Picker("Period", selection: $period) {
                ForEach(SpendingPeriod.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        } content: {
            if split.slices.isEmpty {
                Text("Nothing spent between \(Formats.date(days.from)) and \(Formats.date(days.to)).").foregroundStyle(.secondary)
            } else {
                HStack(alignment: .center, spacing: Space.xxl) {
                    SpendingPie(split: split, pointed: $pointed)
                        .frame(width: Layout.chartHeight, height: Layout.chartHeight)
                    VStack(spacing: 0) {
                        ForEach(split.slices) { slice in
                            SliceRow(slice: slice, pointed: $pointed) {
                                slice.name.map { SpendingSplit.payments(ledger.records, in: $0, from: days.from, to: days.to) } ?? []
                            }
                        }
                    }
                }
            }
            Text("\(Formats.date(days.from)) – \(Formats.date(days.to)). Transfers between your accounts and planned payments aren’t counted.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

extension SpendingPeriod {
    var title: LocalizedStringResource {
        switch self {
        case .thisMonth: "This Month"
        case .lastMonth: "Last Month"
        case .year: "Last 12 Months"
        }
    }
}

extension YearReport.Category {
    /// The name as shown.
    var title: String { Self.title(of: name) }

    static func title(of name: String) -> String {
        name == YearReport.uncategorized ? String(localized: "Uncategorized") : Categories.display(name)
    }
}

extension SpendingSplit.Slice {
    var title: String {
        name.map(YearReport.Category.title) ?? String(localized: "\(parts.count) smaller categories")
    }
    var percent: String { share < 0.005 ? "<1%" : share.formatted(.percent.precision(.fractionLength(0))) }
}

/// The dot that ties a row to its slice.
struct Swatch: View {
    let color: Int?

    var body: some View {
        Circle().fill(Slices.color(color)).frame(width: Layout.swatchSize, height: Layout.swatchSize).accessibilityHidden(true)
    }
}

/// The pie: the total in the middle, or the slice pointed at, here or in the list.
struct SpendingPie: View {
    let split: SpendingSplit
    /// The id of the slice pointed at.
    @Binding var pointed: String?
    /// What the total is.
    var label: LocalizedStringResource = "Spent"

    /// The hole, as a part of the radius: room for an amount like CHF 120'000.
    private static let hole = 0.62

    var body: some View {
        let slice = split.slices.first { $0.id == pointed }
        Chart(split.around) { item in
            SectorMark(angle: .value("Amount", item.amount.double), innerRadius: .ratio(Self.hole), angularInset: 1)
                .foregroundStyle(Slices.color(item.color))
                .opacity(slice == nil || slice == item ? 1 : 0.35)
        }
        .chartLegend(.hidden)
        .overlay {
            VStack(spacing: Space.xs) {
                Text(slice?.title ?? String(localized: label)).font(.callout).foregroundStyle(.secondary)
                    .lineLimit(2).multilineTextAlignment(.center)
                Text(Money.text(slice?.amount ?? split.total)).font(.title3.weight(.semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                if let slice { Text(slice.percent).font(.callout).foregroundStyle(.secondary).monospacedDigit() }
            }
            .frame(maxWidth: Layout.chartHeight * Self.hole - Space.xl)
        }
        .overlay {
            GeometryReader { space in
                Color.clear.contentShape(.rect).onContinuousHover { phase in
                    if case .active(let point) = phase { pointed = self.slice(at: point, in: space.size)?.id } else { pointed = nil }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pie chart of spending by category")
        .accessibilityValue(split.slices.map { "\($0.title) \($0.percent)" }.formatted(.list(type: .and)))
    }

    private func slice(at point: CGPoint, in size: CGSize) -> SpendingSplit.Slice? {
        let x = point.x - size.width / 2, y = point.y - size.height / 2
        let radius = min(size.width, size.height) / 2, distance = (x * x + y * y).squareRoot()
        guard distance <= radius, distance >= radius * Self.hole else { return nil }
        let turn = atan2(x, -y) / (2 * .pi)
        return split.slice(at: turn < 0 ? turn + 1 : turn)
    }
}

/// A category with its amount; a click lists what was paid.
private struct SliceRow: View {
    let slice: SpendingSplit.Slice
    @Binding var pointed: String?
    let payments: () -> [(name: String, times: Int, amount: Decimal)]
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: Space.sm) {
                Swatch(color: slice.color)
                Text(slice.title).lineLimit(1)
                Spacer(minLength: Space.md)
                Text(Money.text(slice.amount)).monospacedDigit()
                Text(slice.percent).foregroundStyle(.secondary).monospacedDigit()
                    .frame(width: Layout.yearLabelWidth, alignment: .trailing)
            }
            .padding(.vertical, Space.xs)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverFill()
        .onHover { pointed = $0 ? slice.id : pointed == slice.id ? nil : pointed }
        .help("Show what was paid")
        .accessibilityElement(children: .combine)
        .popover(isPresented: $isOpen, arrowEdge: .trailing) { SliceDetails(slice: slice, payments: payments()) }
    }
}

/// The biggest payments of a category, or the small categories that share a slice.
private struct SliceDetails: View {
    let slice: SpendingSplit.Slice
    let payments: [(name: String, times: Int, amount: Decimal)]
    private static let most = 10

    var body: some View {
        let lines = slice.name == nil ? slice.parts.map { ($0.title, $0.amount) }
            : payments.map { ($0.times > 1 ? String(localized: "\($0.name), \($0.times) times") : $0.name, $0.amount) }
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack {
                Text(slice.title).font(.headline)
                Spacer()
                Text(Money.text(slice.amount)).font(.headline).monospacedDigit()
            }
            Divider()
            ForEach(Array(lines.prefix(Self.most).enumerated()), id: \.offset) { _, line in
                HStack {
                    Text(line.0).lineLimit(1)
                    Spacer(minLength: Space.md)
                    Text(Money.exact(line.1)).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            if lines.count > Self.most {
                let rest = lines.dropFirst(Self.most)
                HStack {
                    Text("\(rest.count) more")
                    Spacer(minLength: Space.md)
                    Text(Money.exact(rest.reduce(Decimal(0)) { $0 + $1.1 })).monospacedDigit()
                }
                .foregroundStyle(.secondary)
            }
        }
        .padding(Space.lg)
        .frame(width: Layout.popoverWidth)
    }
}
