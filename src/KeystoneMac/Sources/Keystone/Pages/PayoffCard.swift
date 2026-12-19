import SwiftUI
import KeystoneKit

/// Payoff Plan (S-084): when the household is debt-free, the way that costs the least, and what extra money changes.
struct PayoffCard: View {
    @Environment(AppModel.self) private var model
    let payoff: PayoffPlan

    var body: some View {
        let best = payoff.comparison.suggested, planned = payoff.comparison.asPlanned
        DashboardCard("Payoff Plan") {
            if payoff.canSkipLong {
                Toggle("Include Long Debts", isOn: Binding { !model.settings.payoffSkipsLong } set: { model.settings.payoffSkipsLong = !$0; model.save() })
                    .help("Debts that run longer than 10 years, like a mortgage")
            }
        } content: {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(headline(best)).font(.title2.weight(.semibold))
                Text(reason(best, planned)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            PayoffField(title: "Extra a Month", help: "On top of your regular payments, from next month", value: payoff.extra, spare: payoff.spareMonthly,
                        hint: payoff.spareMonthly.map { String(localized: "Your income leaves about \(Money.text($0)) a month over the next 12 months.") }
                            ?? String(localized: "What you can pay on top of your regular payments.")) { model.setPayoff(extra: $0) }
            PayoffField(title: "Once, Now", help: "A one-time payment today, from your savings", value: payoff.once, spare: payoff.spareNow,
                        hint: payoff.spareNow.map { String(localized: "You have about \(Money.text($0)) more than 3 months of living costs.") }
                            ?? String(localized: "Keep 3 months of living costs aside for surprises.")) { model.setPayoff(once: $0) }
            Divider()
            methods(best)
            Divider()
            order(best)
            GuideNote("Worked out on this Mac from your debts; nothing is paid or changed. Ask the lender before you pay early: ending a fixed mortgage early can cost a penalty. Pay overdue bills and taxes first. A guide, not financial advice.")
        }
    }

    private func span(_ day: Day) -> String { Span.text(months: max(1, PayoffComparison.months(until: day, today: payoff.today))) }

    private func headline(_ best: DebtPayoff) -> String {
        guard let end = best.freeOn else { return String(localized: "No end in sight yet") }
        return end <= payoff.today ? String(localized: "Debt-free today") : String(localized: "Debt-free in \(span(end))")
    }

    private func reason(_ best: DebtPayoff, _ planned: DebtPayoff) -> String {
        guard let end = best.freeOn else {
            return String(localized: "Your payments don’t repay everything. Enter an extra amount to see when you would be debt-free.")
        }
        var text: [String] = []
        if let old = planned.freeOn {
            if end < old { text.append(String(localized: "On \(Formats.date(end)) instead of \(Formats.date(old)).")) }
            else { text.append(String(localized: "On \(Formats.date(end)).")) }
            let saved = planned.interest - best.interest
            if saved >= 1 { text.append(String(localized: "You pay \(Money.text(saved)) less interest.")) }
        } else {
            text.append(String(localized: "On \(Formats.date(end)). As planned now, the debts would never end."))
        }
        if let more = payoff.comparison.withMore.freeOn, more < end {
            let months = max(1, PayoffComparison.months(until: end, today: payoff.today) - PayoffComparison.months(until: more, today: payoff.today))
            text.append(String(localized: "Another \(Money.text(PayoffComparison.step)) a month ends it \(Span.text(months: months)) sooner."))
        }
        return text.joined(separator: " ")
    }

    // MARK: The methods side by side

    private func methods(_ best: DebtPayoff) -> some View {
        Grid(alignment: .leading, horizontalSpacing: Space.lg, verticalSpacing: Space.sm) {
            GridRow {
                Text("Way to Pay")
                Text("Debt-Free").gridColumnAlignment(.trailing)
                Text("Takes").gridColumnAlignment(.trailing)
                Text("Interest").gridColumnAlignment(.trailing)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Divider()
            row(payoff.comparison.asPlanned, "As Planned Now", "Each debt by its own payments", suggested: false)
            if payoff.showsBothOrders {
                row(payoff.comparison.highestInterest, "Highest Interest First", "Costs the least", suggested: best.method == .highestInterest)
                row(payoff.comparison.smallestFirst, "Smallest Debt First", "The first debt is gone soonest", suggested: best.method == .smallestFirst)
            } else if payoff.debts.count > 1 {
                // Same result either way for now: still say where extra money belongs.
                if best.method == .highestInterest {
                    row(best, "Highest Interest First", "Extra money saves the most here", suggested: true)
                } else {
                    row(best, "Smallest Debt First", "The first debt is gone soonest", suggested: true)
                }
            } else if payoff.isWorthwhile {
                row(best, "With Your Extra Money", "Everything extra goes into this debt", suggested: true)
            }
        }
    }

    private func row(_ way: DebtPayoff, _ title: LocalizedStringKey, _ detail: LocalizedStringKey, suggested: Bool) -> some View {
        GridRow {
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(spacing: Space.sm) {
                    Text(title).fontWeight(suggested ? .semibold : .regular)
                    if suggested { Label("Suggested", systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(Tone.income) }
                }
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(way.freeOn.map(Formats.date) ?? String(localized: "Never")).monospacedDigit()
            Text(way.freeOn.map { $0 <= payoff.today ? "–" : span($0) } ?? "–")
            Text(way.freeOn == nil ? "–" : Money.text(way.interest)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: The order

    private func order(_ best: DebtPayoff) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text("Put Extra Money Here First").font(.body.weight(.medium))
            ForEach(Array(best.order.enumerated()), id: \.element) { place, index in
                let debt = payoff.debts[index]
                HStack(alignment: .firstTextBaseline, spacing: Space.md) {
                    Text("\(place + 1)").foregroundStyle(.secondary).monospacedDigit().frame(width: Layout.rowIconWidth, alignment: .leading)
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(model.shownName(of: debt))
                        Text(debt.yearlyRate == 0 ? String(localized: "\(Money.text(debt.plan.owed(on: payoff.today))) · no interest")
                             : String(localized: "\(Money.text(debt.plan.owed(on: payoff.today))) · \(debt.yearlyRate.formatted())% a year"))
                            .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Spacer()
                    Text(best.paidOff[index].map { $0 <= payoff.today ? String(localized: "Gone today") : String(localized: "Gone by \(Formats.date($0))") }
                         ?? String(localized: "No end")).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            Text(payoff.debts.count > 1 ? "Keep paying the regular amount on every debt. When one is gone, add its payment to the next one on this list."
                 : "Everything extra goes into this debt")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}

/// An amount to try, with what the figures say is there.
private struct PayoffField: View {
    let title: LocalizedStringKey
    let help: LocalizedStringKey
    let value: Decimal
    let spare: Decimal?
    let hint: String
    let set: (Decimal) -> Void
    @State private var text = ""

    var body: some View {
        HStack(spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title)
                Text(hint).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if let spare, spare != value {
                Button("Use \(Money.text(spare))") { text = Money.number(spare) }
            }
            TextField(title, text: $text, prompt: Text("0"))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .textFieldStyle(.roundedBorder)
                .frame(width: Layout.amountFieldWidth)
                .help(help)
        }
        .onChange(of: text) { set(max(0, Money.parse(text) ?? 0)) }
        .onAppear { text = value > 0 ? Money.number(value) : "" }
    }
}
