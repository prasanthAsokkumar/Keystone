import SwiftData
import SwiftUI
import KeystoneKit

/// Tax estimate: last year's total tax or a rate by hand, and about how much more to pay or get back (S-032).
struct TaxEstimateCard: View {
    @Environment(AppModel.self) private var model
    let year: Int
    @State private var pastText = ""
    @State private var rateText = ""

    var body: some View {
        let payments = model.taxPayments(year)
        let estimate = model.taxEstimate(year)
        DashboardCard("Tax Estimate") {
            Text(paymentsLine(payments)).font(.callout).foregroundStyle(.secondary)
            if let estimate {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("≈ \(Money.text(estimate.total))")
                        .font(.title2.weight(.semibold).monospacedDigit())
                    Text(detail(estimate)).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Label(balanceLine(estimate), systemImage: estimate.isAboutRight ? "checkmark.circle" : estimate.balance > 0 ? "arrow.up.circle" : "arrow.down.circle")
                        .foregroundStyle(estimate.isAboutRight ? .secondary : estimate.balance > 0 ? Tone.warning : Tone.income)
                        .font(.body.weight(.medium))
                }
            } else {
                Text(missingLine).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Form {
                TextField("Total Tax for \(String(year - 1))", text: $pastText, prompt: Text("0"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .onSubmit { model.setTaxAssessment(Money.parse(pastText), for: year - 1) }
                    .help("From the assessment or final bill: canton, commune, church and federal tax together.")
                TextField("Or a Rate by Hand (%)", text: $rateText, prompt: Text("15"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .onSubmit { model.setTaxRate(Money.parse(rateText)) }
            }
            .formStyle(.columns)
            .onChange(of: pastText) { model.setTaxAssessment(Money.parse(pastText), for: year - 1) }
            .onChange(of: rateText) { model.setTaxRate(Money.parse(rateText)) }
            GuideNote("A rough estimate: Keystone uses your own rate, not your canton’s tariffs. A big change in income or deductions makes it rougher. A guide, not tax advice.")
        }
        .onChange(of: year, initial: true) { load() }
    }

    private func load() {
        pastText = model.taxAssessments[year - 1].map { Money.number($0, cents: false) } ?? ""
        rateText = model.settings.taxRate.map { Money.number($0, cents: Money.hasCents($0)) } ?? ""
    }

    private func paymentsLine(_ payments: (booked: Decimal, paid: Decimal)) -> String {
        if payments.booked == 0 { return String(localized: "No tax payments recorded for \(String(year)).") }
        if payments.booked == payments.paid { return String(localized: "\(Money.text(payments.booked)) paid in instalments in \(String(year)).") }
        return String(localized: "\(Money.text(payments.booked)) in instalments in \(String(year)), \(Money.text(payments.paid)) of it paid so far.")
    }

    private func detail(_ estimate: TaxEstimate) -> String {
        switch estimate.source {
        case .assessed:
            String(localized: "From your assessment for \(String(year)).")
        case .pastYear(let past, let rate):
            String(localized: "\(rate.double.formatted(.percent.precision(.fractionLength(1)))) of \(Money.text(estimate.taxable)) income after deductions, the rate of your \(String(past)) tax.")
        case .handRate(let percent):
            String(localized: "\(percent.double.formatted(.number.precision(.fractionLength(0...1))))% of \(Money.text(estimate.taxable)) income after deductions, the rate you entered.")
        }
    }

    private func balanceLine(_ estimate: TaxEstimate) -> String {
        if estimate.isAboutRight { return String(localized: "Your instalments are about right") }
        return estimate.balance > 0 ? String(localized: "About \(Money.text(estimate.balance)) more to pay")
            : String(localized: "About \(Money.text(-estimate.balance)) back")
    }

    private var missingLine: String {
        if let past = model.taxAssessments.keys.filter({ $0 < year }).max(), model.settings.taxRate == nil {
            return String(localized: "Keystone has no income recorded for \(String(past)) to work out your rate from. Enter a rate by hand instead.")
        }
        return String(localized: "Enter last year’s total tax, or a rate, to see an estimate.")
    }
}

/// Bills and papers about tax in the year: open bills first, each opens the document.
struct TaxDocumentsCard: View {
    @Environment(AppModel.self) private var model
    let documents: [Document]

    var body: some View {
        DashboardCard("Tax Papers") {
            VStack(spacing: 0) {
                ForEach(Array(documents.enumerated()), id: \.element.id) { index, document in
                    if index > 0 { Divider() }
                    HStack(alignment: .firstTextBaseline, spacing: Space.md) {
                        Image(systemName: "doc.text").foregroundStyle(.secondary).frame(width: Layout.rowIconWidth)
                        VStack(alignment: .leading, spacing: Space.xs) {
                            Text(document.title)
                            Text([document.sender, Formats.date(document.date)].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let amount = document.amount, document.paidOn == nil {
                            VStack(alignment: .trailing, spacing: Space.xs) {
                                Text(Money.text(amount)).monospacedDigit()
                                if let due = document.dueDate {
                                    Text("Due \(Formats.date(due))").font(.callout)
                                        .foregroundStyle(due < .today ? Tone.negative : .secondary)
                                }
                            }
                        }
                    }
                    .padding(.vertical, Space.sm)
                    .contentShape(.rect)
                    .hoverFill()
                    .onTapGesture(count: 2) { model.open(document) }
                    .contextMenu {
                        Button("Open") { model.open(document) }
                        Button("Edit") { model.edit(document) }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAction(named: "Open") { model.open(document) }
                }
            }
        }
    }
}
