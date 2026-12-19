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
        let items = SpendingItems(records: ledger.records, from: days.from, to: days.to)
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
                    SpendingPie(split: split, pointed: $pointed) { items.of($0) }
                        .frame(width: Layout.chartHeight, height: Layout.chartHeight)
                    VStack(spacing: 0) {
                        ForEach(split.slices) { slice in
                            SliceRow(slice: slice, pointed: $pointed) { items.of(slice) }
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

/// What was paid, for the list a click opens.
struct SpendingItems {
    struct Group: Identifiable {
        let category: YearReport.Category
        let payments: [SpendingSplit.Payment]
        var id: String { category.name }
    }

    let records: [EntryRecord]
    let from, to: Day

    /// The payments of a slice; the small ones together have a group each.
    func of(_ slice: SpendingSplit.Slice) -> [Group] { slice.categories.map(of) }

    func of(_ category: YearReport.Category) -> Group { Group(category: category, payments: payments(category.name)) }

    private func payments(_ name: String) -> [SpendingSplit.Payment] { SpendingSplit.payments(records, in: name, from: from, to: to) }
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
    /// What a click on a slice lists.
    let items: (SpendingSplit.Slice) -> [SpendingItems.Group]
    @State private var opened: SpendingSplit.Slice?
    /// Where it was clicked, for the popover's arrow.
    @State private var anchor = UnitPoint.center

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
                .onTapGesture { point in
                    anchor = UnitPoint(x: point.x / max(space.size.width, 1), y: point.y / max(space.size.height, 1))
                    opened = self.slice(at: point, in: space.size)
                }
                .pointerStyle(slice == nil ? nil : .link)
                .popover(item: $opened, attachmentAnchor: .point(anchor)) { SpendingDetails(title: $0.title, amount: $0.amount, groups: items($0)) }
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
    let items: () -> [SpendingItems.Group]

    var body: some View {
        SpendingButton(title: slice.title, amount: slice.amount, items: items) {
            HStack(spacing: Space.sm) {
                Swatch(color: slice.color)
                Text(slice.title).lineLimit(1)
                Spacer(minLength: Space.md)
                Text(Money.text(slice.amount)).monospacedDigit()
                Text(slice.percent).foregroundStyle(.secondary).monospacedDigit()
                    .frame(width: Layout.yearLabelWidth, alignment: .trailing)
            }
            .padding(.vertical, Space.xs)
        }
        .onHover { pointed = $0 ? slice.id : pointed == slice.id ? nil : pointed }
    }
}

/// A row that opens the list of what was paid.
struct SpendingButton<Content: View>: View {
    let title: String
    let amount: Decimal
    let items: () -> [SpendingItems.Group]
    @ViewBuilder let content: Content
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: { content.contentShape(.rect) }
            .buttonStyle(.plain)
            .hoverFill()
            .help("Show what was paid")
            .accessibilityElement(children: .combine)
            .popover(isPresented: $isOpen, arrowEdge: .trailing) { SpendingDetails(title: title, amount: amount, groups: items()) }
    }
}

/// Everything paid in a category, or in each of the small categories that share a slice.
struct SpendingDetails: View {
    let title: String
    let amount: Decimal
    let groups: [SpendingItems.Group]

    private static let linesBeforeScrolling = 8

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(Money.exact(amount)).font(.headline).monospacedDigit()
            }
            Divider()
            // As tall as its lines, and scrolls when there are many.
            if groups.reduce(0, { $0 + $1.payments.count }) + (groups.count > 1 ? groups.count : 0) > Self.linesBeforeScrolling {
                ScrollView { lines.padding(.trailing, Space.md) }.frame(height: Layout.popoverListHeight)
            } else {
                lines
            }
        }
        .padding(Space.lg)
        .frame(width: Layout.popoverWidth)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            ForEach(groups) { group in
                if groups.count > 1 {
                    line(Text(group.category.title).fontWeight(.medium), group.category.amount).padding(.top, group.id == groups.first?.id ? 0 : Space.sm)
                }
                ForEach(Array(group.payments.enumerated()), id: \.offset) { _, payment in
                    VStack(alignment: .leading, spacing: 0) {
                        line(Text(payment.name.isEmpty ? group.category.title : payment.name), payment.amount)
                        Text(payment.times > 1 ? String(localized: "\(payment.times) times, last on \(Formats.date(payment.last))") : Formats.date(payment.last))
                            .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func line(_ name: Text, _ amount: Decimal) -> some View {
        HStack(alignment: .firstTextBaseline) {
            name.lineLimit(2)
            Spacer(minLength: Space.md)
            Text(Money.exact(amount)).monospacedDigit()
        }
    }
}
