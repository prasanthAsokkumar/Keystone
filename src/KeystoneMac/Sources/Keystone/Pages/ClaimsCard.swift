import SwiftData
import SwiftUI
import KeystoneKit

/// Medical Bills (S-080): what to send to the health insurer, what is waiting for an answer, and what came back.
struct ClaimsCard: View {
    @Environment(AppModel.self) private var model
    // Redraws when a bill or a policy changes.
    @Query private var documents: [Document]
    @Query private var policies: [InsurancePolicy]
    @State private var showAll = false

    var body: some View {
        let claims = model.claims()
        let paidBack = model.claimsPaidBack(in: Day.today.year, shownOnly: true)
        DashboardCard("Medical Bills") {
            if claims.count > 1 {
                Button("None to Claim") { model.nothingToClaim(claims.map(\.document)) }
                    .help("Take all these bills off the list, for example when they were settled long ago")
            }
        } content: {
            if claims.isEmpty {
                Text("Bills from doctors, hospitals and pharmacies show here until the health insurer has answered.").foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array((showAll ? claims : Array(claims.prefix(6))).enumerated()), id: \.element.id) { index, claim in
                        if index > 0 { Divider() }
                        ClaimRow(claim: claim)
                    }
                }
                if claims.count > 6 {
                    Button(showAll ? "Show Less" : "Show All \(claims.count)") { showAll.toggle() }.buttonStyle(.link)
                }
            }
            if paidBack > 0 {
                Divider()
                HStack {
                    Text("Paid Back in \(String(Day.today.year))")
                    Spacer()
                    Text(Money.exact(paidBack)).monospacedDigit().foregroundStyle(Tone.income)
                }
                .accessibilityElement(children: .combine)
            }
            GuideNote("Send bills below the deductible too: they count towards it. A claim runs out 5 years after the bill. Some hospitals and pharmacies bill the insurer directly. A guide, not advice.")
        }
    }
}

private struct ClaimRow: View {
    @Environment(AppModel.self) private var model
    let claim: HealthClaim
    @State private var entering = false
    @State private var amountText = ""

    var body: some View {
        let bill = claim.document
        HStack(spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(bill.title).font(.body.weight(.medium))
                Text([bill.sender, bill.member?.name ?? "", Formats.date(bill.date)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: Space.md)
            VStack(alignment: .trailing, spacing: Space.xs) {
                Text(Money.exact(bill.amount ?? 0)).monospacedDigit()
                Text(status).font(.callout)
                    .foregroundStyle(HealthClaims.needsAttention(claim.stage, billDate: bill.date, today: .today) ? Tone.warning : .secondary)
            }
            Group {
                if claim.stage == .toSend {
                    Button("Mark as Sent") { model.markClaimSent(bill) }
                        .help("Say that you sent the bill to your health insurer")
                } else {
                    Button("Enter Answer…") { entering = true }
                        .help("Enter what the health insurer paid back")
                        .popover(isPresented: $entering, arrowEdge: .bottom) { answer }
                }
            }
            .frame(minWidth: Layout.actionColumnWidth, alignment: .trailing)
            Menu { items } label: { Label("More", systemImage: "ellipsis").labelStyle(.iconOnly) }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.borderless)
                .fixedSize()
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .contextMenu { items }
        .accessibilityElement(children: .contain)
    }

    private var status: String {
        if case .waiting(let since) = claim.stage { return String(localized: "Sent \(Formats.date(since))") }
        return String(localized: "Not sent yet")
    }

    @ViewBuilder private var items: some View {
        Button("Open Document") { model.open(.document(claim.id)) }
        if claim.stage != .toSend { Button("Not Sent Yet") { model.reopenClaim(claim.document) } }
        Button("Nothing to Claim") { model.nothingToClaim([claim.document]) }
    }

    private var answer: some View {
        let trimmed = amountText.trimmingCharacters(in: .whitespaces)
        let amount = trimmed.isEmpty ? 0 : Money.parse(amountText)
        let isValid = amount.map { $0 >= 0 && $0 <= claim.document.amount ?? 0 } ?? false
        return VStack(alignment: .leading, spacing: Space.md) {
            Text("What did the insurer pay back?").font(.headline)
            TextField("Paid back", text: $amountText, prompt: Text("0.00"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .monospacedDigit()
            Text(isValid ? "Leave it empty if nothing came back, for example below the deductible." : "Enter an amount up to the bill’s \(Money.exact(claim.document.amount ?? 0)).")
                .font(.callout)
                .foregroundStyle(isValid ? Color.secondary : Tone.negative)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { entering = false }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    entering = false
                    model.finishClaim(claim.document, paidBack: amount ?? 0)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
        }
        .padding(Space.lg)
        .frame(width: Layout.popoverWidth)
    }
}
