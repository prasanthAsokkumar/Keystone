import SwiftUI
import KeystoneKit

/// Ways to Pay Less Tax (S-078): what can still be paid in, what may be missing, and fields for what no booking shows.
struct TaxSavingsCard: View {
    @Environment(AppModel.self) private var model
    let year: Int

    var body: some View {
        let savings = model.taxSavings(year)
        DashboardCard("Ways to Pay Less Tax") {
            if !savings.steps.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(savings.steps.enumerated()), id: \.element.id) { index, step in
                        if index > 0 { Divider() }
                        StepRow(step: step)
                    }
                }
                Divider()
            }
            VStack(alignment: .leading, spacing: Space.sm) {
                Text("Did you pay any of these in \(String(year))?").font(.body.weight(.medium))
                Text("Pillar 3a, buy-ins, childcare, medical costs and donations are counted from your bookings.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(TaxExtra.allCases) { kind in
                    TaxExtraField(year: year, kind: kind, saving: savings.entered[kind])
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: Space.sm) {
                Text("Also Think Of").font(.body.weight(.medium))
                ForEach(savings.reminders) { reminder in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(reminder.title)
                        Text(reminder.detail).font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            GuideNote("Each saving is worked out on its own; together they save a little less. Deduct only what you can prove. A guide, not tax advice.")
        }
    }
}

private struct StepRow: View {
    @Environment(AppModel.self) private var model
    let step: TaxSavings.Step

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(step.title)
                Text(step.detail).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if let saving = step.saving, saving >= 1 { SavingText(saving: saving) }
            Button("Show") { model.act(on: step.action) }
                .accessibilityLabel("Show: \(step.title)")
        }
        .padding(.vertical, Space.sm)
    }
}

private struct SavingText: View {
    let saving: Double

    var body: some View {
        Text("≈ \(Money.text(Decimal(saving.rounded()))) less tax")
            .foregroundStyle(Tone.income)
            .monospacedDigit()
    }
}

private struct TaxExtraField: View {
    @Environment(AppModel.self) private var model
    let year: Int
    let kind: TaxExtra
    let saving: Double?
    @State private var text = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(kind.title)
                Text(kind.help).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: Space.xs) {
                TextField(String(localized: kind.title), text: $text, prompt: Text("0"))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .textFieldStyle(.roundedBorder)
                    .frame(width: Layout.amountFieldWidth)
                if let saving, saving >= 1 { SavingText(saving: saving).font(.callout) }
            }
        }
        .onChange(of: text) { model.setTaxExtra(Money.parse(text), kind, for: year) }
        .onChange(of: year, initial: true) {
            text = model.taxExtras(year)[kind].map { Money.number($0, cents: Money.hasCents($0)) } ?? ""
        }
    }
}
