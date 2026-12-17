import SwiftUI

/// Keystone on an iPhone (S-073): what the Mac sent, and what to send back. docs/PHONE-SYNC.md has the rules.
@main
struct PhoneApp: App {
    @State private var store = PhoneStore()
    @State private var lock = PhoneLock()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if store.isPaired { MainView() } else { PairView() }
            }
            .coveredWhenLocked()
            .environment(store)
            .environment(lock)
            // Whoever just paired is there: no need to ask at once.
            .onChange(of: store.isPaired) { if store.isPaired { lock.justPaired() } }
            .task { await store.testingPair() }
            .onChange(of: phase, initial: true) { _, phase in
                switch phase {
                case .background: lock.lock()
                case .active:
                    Task {
                        store.loadIfNeeded()
                        if store.isPaired { await lock.unlockOnReturn() }
                        await store.sync()
                    }
                default: break
                }
            }
        }
    }
}

struct MainView: View {
    @Environment(PhoneStore.self) private var store

    var body: some View {
        @Bindable var store = store
        TabView(selection: $store.tab) {
            Tab("Today", systemImage: "sun.max", value: PhoneTab.today) { TodayView() }
            Tab("Appointments", systemImage: "calendar", value: PhoneTab.appointments) { AppointmentsView() }
            Tab("Documents", systemImage: "doc.text", value: PhoneTab.documents) { DocumentsView() }
            Tab("Contracts", systemImage: "signature", value: PhoneTab.contracts) { ContractsView() }
            Tab("Emergency", systemImage: "cross.case", value: PhoneTab.people) { PeopleView() }
        }
        .sheet(item: $store.adding) { what in
            Group {
                switch what {
                case .expense: ExpenseForm()
                case .task: TaskForm()
                case .appointment(let meeting): AppointmentForm(editing: meeting)
                case .scan: ScanSheet()
                case .settings: SettingsView()
                }
            }
            .coveredWhenLocked()
        }
    }
}

enum PhoneTab: Hashable { case today, appointments, documents, contracts, people }
