import SwiftData
import SwiftUI
import KeystoneKit

/// Settings > Accounts: every account with its balance today, Edit, and Match Bank Balance (S-001, S-009).
struct AccountsSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var accounts: [Account]
    @Query private var entries: [Entry]
    @Query private var debts: [Debt]
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        let ledger = Ledger(accounts: accounts, entries: entries, debts: debts, financialYearStartMonth: settings.first?.financialYearStartMonth ?? 1)
        Section {
            if ledger.accounts.isEmpty {
                Text("No accounts yet. Add the account your salary arrives in.")
                    .foregroundStyle(.secondary)
            }
            ForEach(ledger.accounts) { account in
                AccountRow(account: account, balance: ledger.balance(of: account), isMain: account == ledger.accounts.first)
            }
        } footer: {
            HStack {
                Text("Entries without an account belong to the first one.")
                    .font(.footnote).foregroundStyle(.secondary)
                Spacer()
                Button("Add Account") { model.newAccount(inSettings: true) }
            }
        }
    }
}

private struct AccountRow: View {
    @Environment(AppModel.self) private var model
    let account: Account
    let balance: Decimal
    let isMain: Bool
    @State private var matching = false

    var body: some View {
        LabeledContent {
            HStack(spacing: Space.sm) {
                Text(Money.text(balance, cents: true))
                    .monospacedDigit()
                    .foregroundStyle(balance < 0 ? Tone.negative : .primary)
                Button("Match Bank Balance", systemImage: "checkmark.circle") { matching = true }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Set this account to what your bank shows today")
                    .accessibilityLabel("Match bank balance for \(account.name)")
                    .popover(isPresented: $matching, arrowEdge: .bottom) {
                        MatchBalance(account: account, balance: balance) { matching = false }
                    }
                Button("Edit", systemImage: "pencil") { model.editAccount(account) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Edit this account")
            }
        } label: {
            Label {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(account.name).lineLimit(1).help(account.name)
                    Text(details).font(.callout).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: account.kind.symbol)
            }
        }
        .contextMenu {
            Button("Edit") { model.editAccount(account) }
            Button("Match Bank Balance…") { matching = true }
        }
    }

    private var details: String {
        var parts = [account.kind.title]
        if account.overdraftLimit > 0 {
            parts.append(account.kind == .creditCard
                ? String(localized: "Limit \(Money.text(account.overdraftLimit))")
                : String(localized: "Overdraft \(Money.text(account.overdraftLimit))"))
        }
        if isMain { parts.append(String(localized: "Main")) }
        return parts.joined(separator: " · ")
    }
}

/// The Match Bank Balance popover: one field, prefilled with Keystone's figure.
struct MatchBalance: View {
    @Environment(AppModel.self) private var model
    let account: Account
    let balance: Decimal
    let close: () -> Void
    @State private var text = ""
    @State private var showError = false

    var body: some View {
        Form {
            TextField("Balance at the Bank Today", text: $text)
                .multilineTextAlignment(.trailing).monospacedDigit()
            if showError { Text("Enter an amount.").font(.callout).foregroundStyle(Tone.negative) }
            HStack {
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Match") {
                    guard let amount = Money.parse(text) else { showError = true; return }
                    model.matchBalance(of: account, to: amount)
                    close()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(Space.lg)
        .frame(width: Layout.popoverWidth)
        .onAppear { text = Money.number(balance) }
    }
}
