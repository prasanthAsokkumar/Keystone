import SwiftData
import SwiftUI
import KeystoneKit

/// Cheapest Deductible (S-085): per person, what the medical costs say about the deductible, and by when to change it.
struct DeductibleCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    // Redraws when a policy or a bill changes.
    @Query private var policies: [InsurancePolicy]
    @Query private var documents: [Document]
    /// For pictures: the first person's comparison is open.
    var openFirst = false

    var body: some View {
        let lines = model.deductibleLines()
        DashboardCard("Cheapest Deductible") {
            if let year = model.deductibleSeason(), !model.isRestricted {
                Button("Mark as Checked") { model.markDeductiblesChecked(for: year) }
                    .help("No more reminders about this until next autumn")
            }
            Button("Compare Insurers") { if let page = URL(string: "https://www.priminfo.admin.ch") { openURL(page) } }
                .help("Open the government’s premium calculator in your browser; nothing about you is sent")
        } content: {
            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                if index > 0 { Divider() }
                DeductibleRow(line: line, isOpen: openFirst && index == 0)
            }
            GuideNote("Premiums are worked out with the largest discount allowed, 70% of the extra risk; ask your insurer for the exact ones. A lower deductible must reach the insurer by 30 November, a higher one by 31 December, with some insurers sooner. Dentists and glasses don’t count. A guide, not advice.")
        }
    }
}

private struct DeductibleRow: View {
    @Environment(AppModel.self) private var model
    let line: DeductibleLine
    @State var isOpen: Bool
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(spacing: Space.md) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(line.name).font(.body.weight(.medium))
                    Text(line.policy.deductible.map { String(localized: "\(line.policy.insurer) · deductible \(Money.text($0))") } ?? line.policy.insurer)
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: Space.xs) {
                    Text("Medical Costs a Year")
                    if !line.recorded.isEmpty {
                        Text(line.recorded.map { "\(String($0.year)): \(Money.text($0.costs))" }.joined(separator: " · "))
                            .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                TextField("Medical Costs a Year", text: $text, prompt: Text(line.recorded.isEmpty ? "" : Money.number(line.costs ?? 0, cents: false)))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .textFieldStyle(.roundedBorder)
                    .frame(width: Layout.amountFieldWidth)
                    .help("What doctors, medicines and hospital cost in all, also what the insurer paid. Empty takes the average of your bills.")
            }
            if let check = line.check {
                verdict(check)
                DisclosureGroup("Compare All Deductibles", isExpanded: $isOpen) { table(check).padding(.top, Space.sm) }
            } else if !line.hasDeductible {
                HStack {
                    Text("Enter the deductible on the policy to compare.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Edit") { model.edit(line.policy) }
                }
            } else {
                Text("Enter about what doctors, medicines and hospital cost a year. \(rule)")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: text) { model.setExpectedCosts(Money.parse(text).map { max(0, $0) }, for: line.policy) }
        .onAppear { text = line.policy.expectedCosts.map { Money.number($0, cents: false) } ?? "" }
    }

    /// Where the lowest deductible starts to be cheaper than the highest.
    private var rule: String {
        let levels = DeductibleCheck.levels(isChild: line.isChild)
        let from = Money.text(AppModel.rounded(DeductibleCheck.breakEven(isChild: line.isChild), to: 10))
        return String(localized: "Below about \(from) a year \(Money.text(levels[levels.count - 1])) is cheapest, above it \(Money.text(levels[0])).")
    }

    private func verdict(_ check: DeductibleCheck) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
            Image(systemName: check.shouldChange ? "arrow.right.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(check.shouldChange ? Tone.warning : Tone.income)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.xs) {
                if check.shouldChange {
                    Text("Change to \(Money.text(check.best.deductible)): about \(Money.text(check.saving)) less a year").fontWeight(.medium)
                    if line.policy.expectedCosts == nil {
                        Text("Check the medical costs first: Keystone only knows the bills you filed.").font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(how(check)).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Your deductible fits: \(Money.text(check.current.deductible))").fontWeight(.medium)
                    Text(rule).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func how(_ check: DeductibleCheck) -> String {
        let change = DeductibleCheck.change(from: check.current.deductible, to: check.best.deductible, today: .today)
        let when = String(localized: "Possible from \(Formats.date(change.starts)); the insurer must have your letter by \(Formats.date(change.by)).")
        guard check.best.deductible > check.current.deductible else { return when }
        return when + " " + String(localized: "Keep \(Money.text(check.best.worstCase)) ready: that’s the most you pay yourself in a bad year.")
    }

    private func table(_ check: DeductibleCheck) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: Space.lg, verticalSpacing: Space.sm) {
            GridRow {
                Text("Deductible").frame(maxWidth: .infinity, alignment: .leading)
                Text("Premiums, About")
                Text("You Pay Yourself")
                Text("Total a Year")
                Text("Against Now")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Divider()
            ForEach(check.options) { option in
                GridRow {
                    HStack(spacing: Space.sm) {
                        Text(Money.text(option.deductible))
                        if option == check.best {
                            Label("Cheapest", systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(Tone.income)
                        }
                        if option == check.current { Text("Now").font(.callout).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(option.premium.map { Money.text($0) } ?? "–")
                    Text(Money.text(option.ownCosts))
                    Text(option.total.map { Money.text($0) } ?? "–")
                    Text(option == check.current ? "–" : Money.signed(option.difference))
                }
                .fontWeight(option == check.best ? .semibold : .regular)
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
        }
    }
}
