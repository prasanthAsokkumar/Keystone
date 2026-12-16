import SwiftData
import SwiftUI
import KeystoneKit

/// Contracts & Dates: contracts with their notice deadlines (S-020), important dates (S-021) and warranties (S-022).
struct ContractsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tab = model.tab(of: .contracts) ?? .contracts
        Group {
            switch tab {
            case .contracts: ContractsTab()
            case .dates: DatesTab()
            case .warranties: WarrantiesTab()
            default: PlaceholderPage(place: .contracts, tab: tab)
            }
        }
        .navigationTitle("Contracts & Dates")
        .navigationSubtitle(Text(tab.title))
        .toolbar {
            ToolbarItem {
                switch tab {
                case .dates:
                    Button("Add Important Date", systemImage: "plus") { model.newDate() }
                        .help("Add a passport, ID or other date with a reminder")
                case .warranties:
                    Button("Add Warranty", systemImage: "plus") { model.newWarranty() }
                        .help("Add something you bought, with its receipt")
                default:
                    Button("Add Contract", systemImage: "plus") { model.newContract() }
                        .help("Add a contract")
                }
            }
        }
    }
}

/// Every contract, and the notice deadlines of the next 12 months with insurance's.
private struct ContractsTab: View {
    @Environment(AppModel.self) private var model
    @Query private var contracts: [Contract]
    @Query private var policies: [InsurancePolicy]

    var body: some View {
        let today = Day.today
        let ordered = model.sorted(contracts.filter { model.inView($0.member) }, list: .contracts, options: SortOptions.contracts(today: today))
        // Read so the deadlines redraw when a policy changes.
        let _ = policies.count
        let deadlines = model.deadlinesNextYear(today: today)
        if ordered.isEmpty && deadlines.isEmpty {
            ContentUnavailableView {
                Label("No Contracts", systemImage: SidebarItem.contracts.symbol)
            } description: {
                Text("Phone, internet, gym or rent: see when to cancel.")
            } actions: {
                Button("Add Contract") { model.newContract() }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    DashboardCard("Contracts") {
                        if ordered.count > 1 { SortMenu(list: .contracts, options: SortOptions.contracts(today: today)) }
                    } content: {
                        if ordered.isEmpty {
                            Text("No contracts yet. Insurance deadlines are listed below.").foregroundStyle(.secondary)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(ordered.enumerated()), id: \.element.id) { index, contract in
                                    if index > 0 { Divider() }
                                    ContractRow(contract: contract, today: today)
                                        .reorderable(contract, in: ordered, when: model.listSort(.contracts) == nil)
                                }
                            }
                        }
                    }
                    .gridProbe("contracts", area: "contracts")
                    DashboardCard("Notice Deadlines in the Next 12 Months") {
                        if deadlines.isEmpty {
                            Text("No deadlines in the next 12 months.").foregroundStyle(.secondary)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(deadlines.enumerated()), id: \.offset) { index, row in
                                    if index > 0 { Divider() }
                                    DeadlineRow(item: row.item, today: today, open: row.open)
                                }
                            }
                        }
                    }
                    .gridProbe("deadlines", area: "contracts")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("contracts")
            }
        }
    }
}

private struct DeadlineRow: View {
    let item: DeadlineItem
    let today: Day
    let open: () -> Void

    var body: some View {
        let days = item.cancelBy.dayNumber - today.dayNumber
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Text(Formats.date(item.cancelBy))
                .monospacedDigit()
                .foregroundStyle(days <= 60 ? Tone.warning : .primary)
                .frame(width: Layout.dateColumnWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(item.title).font(.body.weight(.medium))
                Text(item.detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Text(days == 0 ? String(localized: "Today") : String(localized: "In \(days) days"))
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2, perform: open)
        .contextMenu { Button("Edit", action: open) }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit", open)
    }
}

/// One contract: provider and type, member, cost, and when to cancel.
private struct ContractRow: View {
    @Environment(AppModel.self) private var model
    let contract: Contract
    let today: Day

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: contract.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(contract.provider).font(.body.weight(.medium))
                Text(contract.member.map { "\(String(localized: contract.kind.title)) · \($0.name)" } ?? String(localized: contract.kind.title))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if contract.cost > 0 {
                Text("\(Money.exact(contract.cost)) \(contract.costRecurrence.per)").monospacedDigit()
            }
            VStack(alignment: .trailing, spacing: Space.xs) {
                if contract.hasEnded(today: today) {
                    Text("Ended").foregroundStyle(.secondary)
                } else if model.isCancelling(contract) {
                    Text("Cancellation Sent")
                    Text("Waiting for an answer").font(.callout).foregroundStyle(.secondary)
                } else if let deadline = contract.nextDeadline(today: today) {
                    Text("Cancel by \(Formats.date(deadline.cancelBy))")
                        .foregroundStyle(deadline.cancelBy.dayNumber - today.dayNumber <= 60 ? Tone.warning : .primary)
                    Text(contract.renews ? "Renews \(Formats.date(deadline.end.adding(days: 1)))" : "Ends \(Formats.date(deadline.end))")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("Any time")
                    Text("\(contract.noticeMonths) months’ notice").font(.callout).foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: Layout.deadlineColumnWidth, alignment: .trailing)
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.edit(contract) }
        .contextMenu {
            Button("Edit") { model.edit(contract) }
            if model.canCancel(contract) { Button("Cancel It…") { model.cancel(contract) } }
            Button("Delete", role: .destructive) { model.delete([contract]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(contract) }
    }
}

/// Passport, ID, MFK and other dates, soonest first, with when the reminder comes (S-021).
private struct DatesTab: View {
    @Environment(AppModel.self) private var model
    @Query private var dates: [ImportantDate]

    var body: some View {
        let today = Day.today
        let ordered = dates.filter { model.inView($0.member) }.sorted { $0.next(today: today) < $1.next(today: today) }
        if ordered.isEmpty {
            ContentUnavailableView {
                Label("No Dates", systemImage: "calendar.badge.exclamationmark")
            } description: {
                Text("Passport, ID, driving licence and other dates with a reminder.")
            } actions: {
                Button("Add Important Date") { model.newDate() }
            }
        } else {
            PageScroll {
                DashboardCard("Important Dates") {
                    VStack(spacing: 0) {
                        ForEach(Array(ordered.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider() }
                            DateRow(item: item, today: today)
                        }
                    }
                }
                .gridProbe("dates", area: "contracts")
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("contracts")
            }
        }
    }
}

private struct DateRow: View {
    @Environment(AppModel.self) private var model
    let item: ImportantDate
    let today: Day

    var body: some View {
        let next = item.next(today: today)
        let remind = item.remindOn(today: today)
        let days = next.dayNumber - today.dayNumber
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: item.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(item.title).font(.body.weight(.medium))
                // The type only when the title doesn't already say it.
                let parts = [item.title == String(localized: item.kind.title) ? nil : String(localized: item.kind.title), item.member?.name]
                    .compactMap(\.self)
                if !parts.isEmpty {
                    Text(parts.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: Space.xs) {
                Text(Formats.date(next))
                    .monospacedDigit()
                    .foregroundStyle(days < 0 ? Tone.negative : remind <= today ? Tone.warning : .primary)
                Text(days < 0 ? String(localized: "Passed \(-days) days ago")
                     : remind <= today ? String(localized: "In \(days) days: time to act")
                     : String(localized: "Reminder on \(Formats.date(remind))"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            .frame(minWidth: Layout.deadlineColumnWidth, alignment: .trailing)
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.edit(item) }
        .contextMenu {
            Button("Edit") { model.edit(item) }
            Button("Delete", role: .destructive) { model.delete([item]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(item) }
    }
}

/// What was bought and until when it is covered, still covered first (S-022).
private struct WarrantiesTab: View {
    @Environment(AppModel.self) private var model
    @Query private var warranties: [Warranty]

    var body: some View {
        let today = Day.today
        let warranties = self.warranties.filter { model.inView($0.member) }
        let covered = warranties.filter { $0.until >= today }.sorted { $0.until < $1.until }
        let ended = warranties.filter { $0.until < today }.sorted { $0.until > $1.until }
        if warranties.isEmpty {
            ContentUnavailableView {
                Label("No Warranties", systemImage: "checkmark.shield")
            } description: {
                Text("What you bought, where, and until when it is covered.")
            } actions: {
                Button("Add Warranty") { model.newWarranty() }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    DashboardCard("Covered") {
                        if covered.isEmpty {
                            Text("Nothing is covered any more.").foregroundStyle(.secondary)
                        } else {
                            list(covered, today: today)
                        }
                    }
                    .gridProbe("covered", area: "contracts")
                    if !ended.isEmpty {
                        DashboardCard("Ended") { list(ended, today: today) }
                            .gridProbe("ended", area: "contracts")
                    }
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("contracts")
            }
        }
    }

    private func list(_ warranties: [Warranty], today: Day) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(warranties.enumerated()), id: \.element.id) { index, warranty in
                if index > 0 { Divider() }
                WarrantyRow(warranty: warranty, today: today)
            }
        }
    }
}

private struct WarrantyRow: View {
    @Environment(AppModel.self) private var model
    let warranty: Warranty
    let today: Day

    var body: some View {
        let days = warranty.until.dayNumber - today.dayNumber
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: warranty.receipt == nil ? "bag" : "doc.text")
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
                .help(warranty.receipt == nil ? "No receipt linked" : "Receipt linked")
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(warranty.item).font(.body.weight(.medium))
                let parts = [warranty.store.isEmpty ? nil : warranty.store, Formats.date(warranty.purchased), warranty.member?.name].compactMap(\.self)
                Text(parts.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if warranty.price > 0 {
                Text(Money.exact(warranty.price)).monospacedDigit()
            }
            VStack(alignment: .trailing, spacing: Space.xs) {
                Text(days < 0 ? "Ended \(Formats.date(warranty.until))" : "Until \(Formats.date(warranty.until))")
                    .foregroundStyle(days < 0 ? .secondary : days <= 60 ? Tone.warning : .primary)
                if days >= 0 {
                    Text(days == 0 ? String(localized: "Last day today") : String(localized: "\(days) days left"))
                        .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .frame(minWidth: Layout.deadlineColumnWidth, alignment: .trailing)
        }
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.edit(warranty) }
        .contextMenu {
            if let receipt = warranty.receipt, model.mayRead(receipt.member) {
                Button("Open Receipt") { model.open(receipt) }
                    .disabled(!model.filer.exists(receipt.path))
                Divider()
            }
            if warranty.until >= today, !model.isRestricted { Button("Claim on It…") { model.claim(on: warranty) } }
            Button("Edit") { model.edit(warranty) }
            Button("Delete", role: .destructive) { model.delete([warranty]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(warranty) }
    }
}
