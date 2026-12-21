import SwiftUI
import KeystoneKit

/// What to deal with, soonest first; a tap on the circle ticks a task or bill.
struct TodayView: View {
    @Environment(PhoneStore.self) private var store

    var body: some View {
        // Worked out from the phone's own day, so it's right without the Mac.
        let today = Day.today, data = store.data, due = data.due(today: today)
        let overdue = due.filter { $0.isOverdue(today: today) }, now = due.filter { $0.day == today }, later = due.filter { $0.day > today }
        let open = data.tasks.filter { task in !due.contains { $0.id == task.id } }
        NavigationStack {
            List {
                // Away from the Mac is normal: the bottom line says it, Settings explains it.
                if let trouble = store.trouble, trouble != .notFound { TroubleLabel(trouble: trouble) }
                section("Overdue", overdue, today: today)
                section("Today", now, today: today)
                section("Coming Up", later, today: today)
                if !open.isEmpty {
                    Section("Other Tasks") {
                        ForEach(open) { task in
                            DueRow(line: PhoneDue(id: task.id, kind: .task, title: task.title, owner: task.owner, day: task.due ?? today), showsDay: task.due != nil, today: today)
                        }
                    }
                }
                if later.contains(where: { $0.kind == .cancelPolicy || $0.kind == .cancelContract }) {
                    Text("Notice deadlines follow the terms entered on the Mac. A guide, not advice.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .overlay {
                if due.isEmpty, open.isEmpty, store.trouble == nil || store.trouble == .notFound {
                    ContentUnavailableView("All Clear", systemImage: "checkmark.circle", description: Text("Nothing is due in the next days."))
                }
            }
            .navigationTitle("Today")
            .refreshable { await store.sync() }
            .phoneToolbar()
            .safeAreaInset(edge: .bottom) { SyncLine() }
        }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, _ lines: [PhoneDue], today: Day) -> some View {
        if !lines.isEmpty { Section(title) { ForEach(lines) { DueRow(line: $0, today: today) } } }
    }
}

private struct DueRow: View {
    @Environment(PhoneStore.self) private var store
    let line: PhoneDue
    var showsDay = true
    let today: Day
    @State private var confirming = false

    var body: some View {
        HStack(spacing: 12) {
            if canTick {
                Button(tickTitle, systemImage: "circle") {
                    // A task can be ticked again on the Mac; a bill wrongly marked paid isn't paid.
                    if line.kind == .task { withAnimation { tick() } } else { confirming = true }
                }
                .labelStyle(.iconOnly).font(.title2).buttonStyle(.borderless)
                .confirmationDialog("Mark “\(line.title)” as paid?", isPresented: $confirming, titleVisibility: .visible) {
                    Button("Mark Paid") { withAnimation { tick() } }
                } message: { Text("Keystone only notes it. It never pays anything.") }
            } else {
                Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 28).accessibilityHidden(true)
            }
            if let meeting {
                Button { store.adding = .appointment(meeting) } label: { words.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }
                    .buttonStyle(.plain)
            } else {
                words
                Spacer(minLength: 8)
            }
            if case .bill(let amount) = line.kind { Text(Money.exact(amount)).monospacedDigit() }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(line.title)
            if !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(line.isOverdue(today: today) ? Color.red : .secondary) }
        }
    }

    /// The appointment a tap opens.
    private var meeting: PhoneSnapshot.Meeting? {
        guard case .appointment = line.kind, store.data.takesAppointments == true else { return nil }
        return store.data.appointments.first { $0.id == line.id }
    }

    private var canTick: Bool { switch line.kind { case .bill, .task: true; default: false } }
    private var tickTitle: LocalizedStringKey { line.kind == .task ? "Mark Done" : "Mark Paid" }

    private func tick() {
        let due = store.data.documents.first { $0.id == line.id }?.due
        store.add(PhoneChange(kind: line.kind == .task ? .taskDone : .billPaid, day: .today, target: line.id, due: due))
    }

    private var symbol: String {
        switch line.kind {
        case .bill: "doc.text"
        case .task: "circle"
        case .appointment: "calendar"
        case .cancelPolicy: "umbrella"
        case .cancelContract: "signature"
        case .date(let kind): kind.symbol
        }
    }

    private var detail: String {
        let day = line.day == today ? String(localized: "today") : line.day.text
        let what: String? = switch line.kind {
        case .bill: String(localized: "Due \(day)")
        case .task: showsDay ? String(localized: "Due \(day)") : nil
        case .appointment(let start, let isAllDay): isAllDay ? day : "\(day), \(start.formatted(date: .omitted, time: .shortened))"
        case .cancelPolicy, .cancelContract: String(localized: "Cancel by \(day)")
        case .date: day
        }
        return [what, store.data.isAdmin ? line.owner : nil].compactMap { $0 }.joined(separator: " · ")
    }
}

/// "Synced 14:32 · 2 to send", at the bottom of Today.
struct SyncLine: View {
    @Environment(PhoneStore.self) private var store

    var body: some View {
        HStack(spacing: 8) {
            if store.isSyncing { ProgressView().controlSize(.small) }
            Text(text).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var text: String {
        if store.isSyncing { return String(localized: "Syncing with the Mac…") }
        let when = (store.synced?.madeAt).map { String(localized: "Synced \($0.formatted(date: Calendar.current.isDateInToday($0) ? .omitted : .abbreviated, time: .shortened))") }
        let left = store.waiting.isEmpty ? nil : String(localized: "\(store.waiting.count) to send")
        let away = store.trouble == .notFound ? String(localized: "Mac not in reach") : nil
        return [away, when, left].compactMap { $0 }.joined(separator: " · ")
    }
}

extension Day {
    /// Kept on one line: “4 Dec 2026” never breaks after the 4.
    var text: String { date().formatted(date: .abbreviated, time: .omitted).replacing(" ", with: "\u{00A0}") }
}

extension View {
    /// Add and Settings, the same on every page.
    func phoneToolbar() -> some View { modifier(PhoneToolbar()) }
}

private struct PhoneToolbar: ViewModifier {
    @Environment(PhoneStore.self) private var store

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .topBarLeading) { Button("Settings", systemImage: "gearshape") { store.adding = .settings } }
            ToolbarItem(placement: .primaryAction) {
                Menu("Add", systemImage: "plus") {
                    Button("Scan a Letter", systemImage: "doc.viewfinder") { store.adding = .scan }
                    Button("Add Expense", systemImage: "creditcard") { store.adding = .expense }
                    Button("Add Task", systemImage: "checklist") { store.adding = .task }
                    if store.data.takesAppointments == true {
                        Button("Add Appointment", systemImage: "calendar.badge.plus") { store.adding = .appointment(nil) }
                    }
                    if store.data.shopping != nil {
                        Button("Add to Shopping List", systemImage: "cart.badge.plus") { store.adding = .shopping(nil) }
                    }
                }
            }
        }
    }
}

/// Switches between the documents and the contracts, which share a tab.
struct PapersPicker: ToolbarContent {
    @Bindable var store: PhoneStore

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Show", selection: $store.showsContracts) {
                Text("Documents").tag(false)
                Text("Contracts").tag(true)
            }
            .pickerStyle(.segmented)
        }
    }
}
