import SwiftData
import SwiftUI
import KeystoneKit

/// The year's tax: about how much, who gets it, and what is left after the instalments (S-032, S-077).
struct TaxResultCard: View {
    @Environment(AppModel.self) private var model
    let year: Int

    var body: some View {
        let payments = model.taxPayments(year)
        let estimate = model.taxEstimate(year)
        DashboardCard("Your Tax for \(String(year))") {
            if let estimate {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("≈ \(Money.text(estimate.total))")
                        .font(.title2.weight(.semibold).monospacedDigit())
                    Text(detail(estimate)).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if case .tariffs = estimate.source, let tax = model.taxBreakdown(year), let commune = model.taxCommune {
                    VStack(spacing: 0) {
                        row("Federal tax", tax.federal)
                        row("Canton (\(commune.canton))", tax.canton)
                        row("Commune of \(commune.name)", tax.commune)
                        if tax.church > 0 { row("Church tax", tax.church) }
                        if tax.personal > 0 { row("Personal tax", tax.personal) }
                    }
                    if tax.ofWhichWealth >= 1 {
                        Text("\(Money.text(Decimal(tax.ofWhichWealth.rounded()))) of it is tax on what you own.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: Space.xs) {
                    Label(balanceLine(estimate), systemImage: estimate.isAboutRight ? "checkmark.circle" : estimate.balance > 0 ? "arrow.up.circle" : "arrow.down.circle")
                        .foregroundStyle(estimate.isAboutRight ? .secondary : estimate.balance > 0 ? Tone.warning : Tone.income)
                        .font(.body.weight(.medium))
                    Text(paymentsLine(payments)).font(.callout).foregroundStyle(.secondary)
                }
                GuideNote(note(estimate))
            } else {
                Text(missingLine).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(paymentsLine(payments)).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ title: LocalizedStringKey, _ amount: Double) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                Spacer()
                Text(Money.text(Decimal(amount.rounded()))).monospacedDigit()
            }
            .padding(.vertical, Space.sm)
            Divider()
        }
        .accessibilityElement(children: .combine)
    }

    private func detail(_ estimate: TaxEstimate) -> String {
        switch estimate.source {
        case .assessed:
            String(localized: "From your assessment for \(String(year)).")
        case .tariffs(let tariffYear):
            String(localized: "With the \(String(tariffYear)) tax rates, about \(Money.text(TaxResultCard.monthly(estimate.total))) a month.")
        case .pastYear(let past, let rate):
            String(localized: "\(rate.double.formatted(.percent.precision(.fractionLength(1)))) of \(Money.text(estimate.taxable)) income after deductions, the rate of your \(String(past)) tax.")
        case .handRate(let percent):
            String(localized: "\(percent.double.formatted(.number.precision(.fractionLength(0...1))))% of \(Money.text(estimate.taxable)) income after deductions, the rate you entered.")
        }
    }

    private static func monthly(_ total: Decimal) -> Decimal { Decimal((total.double / 12).rounded()) }

    private func note(_ estimate: TaxEstimate) -> LocalizedStringKey {
        if case .tariffs = estimate.source {
            return "Worked out on this Mac from the published rates and the usual deductions. Not counted: commuting and meals, a home’s rental value, and reliefs for low incomes. A guide, not tax advice."
        }
        return "A rough estimate from your own rate. Choose your commune to use its tax rates. A guide, not tax advice."
    }

    private func paymentsLine(_ payments: (booked: Decimal, paid: Decimal)) -> String {
        if payments.booked == 0 { return String(localized: "No tax payments recorded for \(String(year)).") }
        if payments.booked == payments.paid { return String(localized: "\(Money.text(payments.booked)) paid in instalments in \(String(year)).") }
        return String(localized: "\(Money.text(payments.booked)) in instalments in \(String(year)), \(Money.text(payments.paid)) of it paid so far.")
    }

    private func balanceLine(_ estimate: TaxEstimate) -> String {
        if estimate.isAboutRight { return String(localized: "Your instalments are about right") }
        return estimate.balance > 0 ? String(localized: "About \(Money.text(estimate.balance)) more to pay")
            : String(localized: "About \(Money.text(-estimate.balance)) back")
    }

    private var missingLine: String {
        model.taxCommune == nil ? String(localized: "Choose your commune to see about how much tax you’ll pay.")
            : String(localized: "Add this year’s salary to see about how much tax you’ll pay.")
    }
}

/// What the estimate rests on: commune, returns, children and church, and the household's own figures (S-032, S-077).
struct TaxBasisCard: View {
    @Environment(AppModel.self) private var model
    let year: Int
    @State private var choosing = false
    @State private var pastText = ""
    @State private var rateText = ""

    var body: some View {
        let adults = model.taxAdults(year)
        let children = model.taxChildAges(year).count
        DashboardCard("What It’s Based On") {
            Form {
                LabeledContent("Commune") {
                    Button(model.taxCommune?.title ?? String(localized: "Choose…")) { choosing = true }
                        .help("Choose where you pay tax")
                        .popover(isPresented: $choosing, arrowEdge: .bottom) { CommuneChooser { choosing = false } }
                }
                if adults.count > 1 {
                    Picker("Tax Return", selection: Binding { model.settings.taxSeparately } set: { model.setTaxSeparately($0) }) {
                        Text("One, married").tag(false)
                        Text("One each").tag(true)
                    }
                    .help("Married couples and registered partners file one return together.")
                }
                ForEach(adults) { adult in
                    Picker("Church, \(firstName(adult))", selection: Binding { TaxChurch(rawValue: adult.taxChurch) ?? .none } set: { model.setTaxChurch($0, for: adult) }) {
                        Text("No Church").tag(TaxChurch.none)
                        Text("Reformed").tag(TaxChurch.protestant)
                        Text("Roman Catholic").tag(TaxChurch.roman)
                        Text("Christian Catholic").tag(TaxChurch.christian)
                    }
                }
                LabeledContent("Children", value: String(children))
                    .help("Members under 18 at the end of the year, from their birth dates on Household.")
            }
            .formStyle(.columns)
            Divider()
            Form {
                TextField("Total Tax for \(String(year - 1))", text: $pastText, prompt: Text("0"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .onSubmit { model.setTaxAssessment(Money.parse(pastText), for: year - 1) }
                    .help("From the assessment or final bill: canton, commune, church and federal tax together.")
                if model.taxCommune == nil {
                    TextField("Or a Rate by Hand (%)", text: $rateText, prompt: Text("15"))
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .onSubmit { model.setTaxRate(Money.parse(rateText)) }
                }
            }
            .formStyle(.columns)
            .onChange(of: pastText) { model.setTaxAssessment(Money.parse(pastText), for: year - 1) }
            .onChange(of: rateText) { model.setTaxRate(Money.parse(rateText)) }
        }
        .onChange(of: year, initial: true) { load() }
    }

    private func firstName(_ member: Member) -> String { member.name.split(separator: " ").first.map(String.init) ?? member.name }

    private func load() {
        pastText = model.taxAssessments[year - 1].map { Money.number($0, cents: false) } ?? ""
        rateText = model.settings.taxRate.map { Money.number($0, cents: Money.hasCents($0)) } ?? ""
    }
}

/// Finds one of some 2,100 communes by name.
private struct CommuneChooser: View {
    @Environment(AppModel.self) private var model
    let done: () -> Void
    @State private var search = ""
    @State private var selection: Int?
    @FocusState private var isSearching: Bool

    private var found: [TaxCommune] {
        let words = search.trimmingCharacters(in: .whitespaces)
        let all = TaxTariffs.shared.communes
        guard !words.isEmpty else { return all }
        let matches = all.filter { $0.title.localizedStandardContains(words) }
        // Names that start with what was typed come first.
        return matches.filter { $0.name.lowercased().hasPrefix(words.lowercased()) } + matches.filter { !$0.name.lowercased().hasPrefix(words.lowercased()) }
    }

    var body: some View {
        VStack(spacing: Space.sm) {
            TextField("Search", text: $search, prompt: Text("Commune or canton"))
                .textFieldStyle(.roundedBorder)
                .focused($isSearching)
                .onSubmit { choose(selection.flatMap { TaxTariffs.shared.commune($0) } ?? found.first) }
            List(found, selection: $selection) { commune in
                Text(commune.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture { choose(commune) }
                    .accessibilityAddTraits(.isButton)
            }
            .listStyle(.plain)
        }
        .padding(Space.md)
        .frame(width: Layout.asideWidth, height: Layout.asideWidth)
        .onAppear {
            selection = model.taxCommune?.id
            isSearching = true
        }
    }

    private func choose(_ commune: TaxCommune?) {
        guard let commune else { return }
        model.setTaxCommune(commune)
        done()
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
