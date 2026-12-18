import SwiftUI
import KeystoneKit

/// Big Bills Reserve (S-079): what to set aside each month for the bills that don't come monthly.
struct BillReserveCard: View {
    @Environment(AppModel.self) private var model
    let reserve: ReserveState
    @State private var showAll = false

    var body: some View {
        let plan = reserve.plan
        DashboardCard("Big Bills Reserve") {
            if !plan.bills.isEmpty { action }
        } content: {
            if plan.bills.isEmpty {
                Text("Add quarterly and yearly expenses to see what to set aside for them each month.").foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("\(Money.text(plan.monthly)) a month").font(.title2.weight(.semibold).monospacedDigit())
                    Text("Covers the \(Money.text(plan.total)) of the next 12 months that don’t come every month.").foregroundStyle(.secondary)
                }
                VStack(spacing: Space.sm) {
                    figure(Text("Needed Today"), plan.neededToday)
                        .help("With this much there today, the monthly amount covers every bill on its day.")
                    if let account = reserve.account {
                        figure(Text("In \(account.name)"), reserve.balance)
                        if reserve.missingToday > 0 {
                            Label("\(Money.text(reserve.missingToday)) more is needed there for the next bills.", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(Tone.warning)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if let transfer = reserve.transfer { figure(Text("Planned a Month"), transfer.amount) }
                }
                Divider()
                VStack(spacing: Space.sm) {
                    ForEach(Array((showAll ? plan.bills : Array(plan.bills.prefix(6))).enumerated()), id: \.offset) { _, bill in
                        HStack(spacing: Space.md) {
                            Text(Formats.date(bill.date)).foregroundStyle(.secondary).monospacedDigit()
                                .frame(width: Layout.dateColumnWidth, alignment: .leading)
                            Text(bill.name).lineLimit(1)
                            Spacer()
                            Text(Money.text(bill.amount)).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if plan.bills.count > 6 {
                    Button(showAll ? "Show Less" : "Show All \(plan.bills.count)") { showAll.toggle() }.buttonStyle(.link)
                }
            }
            GuideNote("From your quarterly, yearly and planned one-time expenses and open bills, from CHF 100 each. Debts aren’t included. You set up the transfer at your bank yourself.")
        }
    }

    private func figure(_ title: Text, _ amount: Decimal) -> some View {
        HStack {
            title
            Spacer()
            Text(Money.text(amount)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var action: some View {
        if let account = reserve.account, reserve.transfer != nil {
            if !reserve.isUpToDate {
                Button("Change to \(Money.text(reserve.plan.monthly)) a Month") { model.planReserve(into: account) }
                    .help("Ends the planned transfer this month and plans a new one from next month")
            }
        } else if !model.reserveAccounts.isEmpty {
            Menu("Set Aside Monthly") {
                ForEach(model.reserveAccounts) { account in
                    Button(account.name) { model.planReserve(into: account) }
                }
            }
            .menuStyle(.button)
            .buttonStyle(.bordered)
            .fixedSize()
            .help("Plan a monthly transfer from your main account into the one you choose")
        } else {
            Button("Add Account") { model.newAccount() }
                .help("Keep the money for big bills apart in a savings account")
        }
    }
}
