import SwiftData
import SwiftUI
import KeystoneKit

/// Debts: what is owed and when it is paid off (S-023, S-024).
struct DebtsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DebtsList()
            .navigationTitle("Debts")
            .toolbar {
                ToolbarItem {
                    let hidden = model.settings.hidesDebtNames
                    Button(hidden ? "Show Debt Names" : "Hide Debt Names", systemImage: hidden ? "eye.slash" : "eye") { model.toggleDebtNames() }
                        .help(hidden ? "Show who each debt is with (Shift-Command-H)"
                              : "Show “Debt 1” instead of the name, everywhere in Keystone (Shift-Command-H)")
                }
                ToolbarItem {
                    Button("Add Debt", systemImage: "plus") { model.newDebt() }
                        .help("Add a loan or other debt")
                }
            }
    }
}

/// What is owed, next month's payments, the fastest way out (S-084), and one card per debt.
private struct DebtsList: View {
    @Environment(AppModel.self) private var model
    @Query private var debts: [Debt]

    var body: some View {
        let today = Day.today
        let ordered = model.sorted(debts.filter { model.inView($0.member) }, list: .debts, options: SortOptions.debts(today: today))
        let plans = ordered.map { ($0, $0.plan) }
        if ordered.isEmpty {
            ContentUnavailableView {
                Label("No Debts", systemImage: "creditcard")
            } description: {
                Text("Loans count in your net worth and in how long the money lasts.")
            } actions: {
                Button("Add Debt") { model.newDebt() }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    tiles(plans, today: today)
                        .gridProbe("tiles", area: "debts")
                    if let payoff = model.payoffPlan(for: ordered, today: today) {
                        PayoffCard(payoff: payoff)
                            .gridProbe("payoff", area: "debts")
                    }
                    VStack(alignment: .leading, spacing: Space.md) {
                        if ordered.count > 1 {
                            HStack {
                                Text("Your Debts").font(.headline)
                                Spacer()
                                SortMenu(list: .debts, options: SortOptions.debts(today: today))
                            }
                        }
                        ForEach(plans, id: \.0.id) { debt, plan in
                            DebtCard(debt: debt, plan: plan, today: today)
                                .reorderable(debt, in: ordered, when: model.listSort(.debts) == nil)
                        }
                    }
                    .gridProbe("debts", area: "debts")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("debts")
            }
        }
    }

    private func tiles(_ plans: [(Debt, DebtPlan)], today: Day) -> some View {
        let owed = plans.reduce(Decimal(0)) { $0 + $1.1.owed(on: today) }
        let nextMonth = today.monthStart.adding(months: 1)
        let monthEnd = nextMonth.adding(months: 1).adding(days: -1)
        let payments = plans.flatMap(\.1.steps).filter { !$0.isExtra && $0.date >= nextMonth && $0.date <= monthEnd }
        let freeBy = plans.allSatisfy(\.1.paysOff) ? plans.compactMap(\.1.payoffDate).max() : nil
        let interest = plans.filter { !$0.1.isOpenEnded }.reduce(Decimal(0)) { $0 + $1.1.interest(after: today) }
        return TileGrid {
            Tile(title: "Still Owed", value: Money.text(owed), negative: false, action: nil) {
                Text("\(plans.count) debts")
            }
            Tile(title: "Payments Next Month", value: Money.text(payments.reduce(0) { $0 + $1.payment }), negative: false, action: nil) {
                Text(nextMonth.date().formatted(.dateTime.month(.wide).year()))
            }
            Tile(title: "Debt-Free By", value: freeBy.map(Formats.date) ?? String(localized: "Not yet planned"), negative: false, action: nil) {
                if freeBy == nil { Text("A debt has no end in its plan.") }
            }
            Tile(title: "Interest Still to Pay", value: Money.text(interest), negative: false, action: nil) {
                if plans.contains(where: \.1.isOpenEnded) { Text("Plus interest-only debts until repaid") }
            }
        }
    }
}

/// One debt: its terms, how much is paid back, and when it ends.
private struct DebtCard: View {
    @Environment(AppModel.self) private var model
    let debt: Debt
    let plan: DebtPlan
    let today: Day
    /// Which popover is open: an extra payment (false) or borrowing more (true).
    @State private var recording: Bool?

    var body: some View {
        let owed = plan.owed(on: today)
        let borrowed = debt.terms.totalBorrowed
        let paid = max(borrowed - owed, 0)
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(model.shownName(of: debt)).font(.headline)
                    Text(termsLine).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Text(Money.exact(owed)).font(.title3.weight(.semibold).monospacedDigit())
            }
            ProgressView(value: borrowed > 0 ? (paid / borrowed).double : 0)
                .accessibilityLabel("Paid back")
                .accessibilityValue("\(Money.text(paid)) of \(Money.text(borrowed))")
            HStack(alignment: .firstTextBaseline) {
                Text("\(Money.text(paid)) of \(Money.text(borrowed)) paid back")
                Spacer()
                Text(endLine)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            let extras = debt.payments.sorted { $0.date < $1.date }
            if !extras.isEmpty {
                VStack(alignment: .leading, spacing: Space.xs) {
                    ForEach(extras) { payment in
                        HStack(spacing: Space.sm) {
                            Image(systemName: payment.isBorrowing ? "arrow.down.circle" : "arrow.up.circle")
                                .foregroundStyle(.secondary)
                            Text(payment.isBorrowing ? "Borrowed \(Money.exact(-payment.amount)) on \(Formats.date(payment.date))"
                                 : "Paid \(Money.exact(payment.amount)) extra on \(Formats.date(payment.date))")
                            Spacer()
                            Button("Delete", systemImage: "xmark") { model.delete(payment) }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .help("Delete this payment")
                        }
                        .font(.callout)
                        .monospacedDigit()
                    }
                }
            }
            HStack(spacing: Space.sm) {
                Button("Extra Payment…") { recording = false }
                    .popover(isPresented: Binding { recording == false } set: { if !$0 { recording = nil } }) {
                        DebtPaymentPopover(debt: debt, borrowed: false) { recording = nil }
                    }
                Button("Borrowed More…") { recording = true }
                    .popover(isPresented: Binding { recording == true } set: { if !$0 { recording = nil } }) {
                        DebtPaymentPopover(debt: debt, borrowed: true) { recording = nil }
                    }
                Spacer()
            }
            .controlSize(.small)
        }
        .card()
        .contentShape(.rect)
        .onTapGesture(count: 2) { model.edit(debt) }
        .contextMenu {
            Button("Edit") { model.edit(debt) }
            Button("Delete", role: .destructive) { model.delete([debt]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(debt) }
    }

    private var termsLine: String {
        let rate = debt.yearlyRate == 0 ? String(localized: "no interest") : String(localized: "\(debt.yearlyRate.formatted())% a year")
        switch debt.repayment {
        case .monthly: return String(localized: "\(Money.exact(debt.monthlyPayment)) a month · \(rate)")
        case .allAtOnce: return String(localized: "All at once on \(Formats.date(debt.firstPayment)) · \(rate)")
        case .interestOnly: return String(localized: "Interest only · \(rate)")
        }
    }

    private var endLine: String {
        if plan.isOpenEnded { return String(localized: "Interest until repaid") }
        guard let payoff = plan.payoffDate else { return String(localized: "Payments don’t cover the interest") }
        if payoff <= today { return String(localized: "Paid off") }
        let left = plan.payments(after: today)
        let interest = plan.interest(after: today)
        let base = left == 1 ? String(localized: "Paid off \(Formats.date(payoff)) · 1 payment left")
            : String(localized: "Paid off \(Formats.date(payoff)) · \(left) payments left")
        return interest > 0 ? base + " · " + String(localized: "\(Money.text(interest)) interest") : base
    }
}

/// Amount and date of an extra payment or of money borrowed on top (S-024).
private struct DebtPaymentPopover: View {
    @Environment(AppModel.self) private var model
    let debt: Debt
    let borrowed: Bool
    let done: () -> Void
    @State private var amountText = ""
    @State private var date = Date.now
    @FocusState private var focused: Bool

    var body: some View {
        let amount = Money.parse(amountText)
        Form {
            TextField(borrowed ? "Borrowed" : "Paid", text: $amountText, prompt: Text("0.00"))
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused($focused)
            DatePicker("On", selection: $date, displayedComponents: .date)
            Text(borrowed ? "The debt grows, and the money comes in as income that isn’t earnings."
                 : "Paid on top of the plan: the debt ends sooner.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel", action: done)
                    .keyboardShortcut(.cancelAction)
                Button(borrowed ? "Add Borrowing" : "Add Payment") {
                    if let amount { model.addPayment(to: debt, amount: amount, on: Day(date), borrowed: borrowed) }
                    done()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled((amount ?? 0) <= 0)
            }
        }
        .padding(Space.lg)
        .frame(width: Layout.popoverWidth)
        .onAppear { focused = true }
    }
}
