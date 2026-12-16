import SwiftUI
import KeystoneKit

struct SettingsView: View {
    @Environment(PhoneStore.self) private var store
    @Environment(PhoneLock.self) private var lock
    @Environment(\.dismiss) private var dismiss
    @State private var disconnecting = false

    var body: some View {
        let data = store.data
        NavigationStack {
            Form {
                Section("Mac") {
                    LabeledContent("Signed In As") { Text(data.person.isEmpty ? String(localized: "Owner of the Mac") : data.person) }
                    LabeledContent("Sees") { data.isAdmin ? Text("Everything") : Text("Only your own things") }
                    if let last = store.synced?.madeAt { LabeledContent("Last Synced", value: last.formatted(date: .abbreviated, time: .shortened)) }
                    LabeledContent("Waiting to Send", value: "\(store.waiting.count)")
                    Button("Sync Now") { Task { await store.sync() } }.disabled(store.isSyncing)
                    if let trouble = store.trouble { TroubleLabel(trouble: trouble) }
                }
                Section {
                    Toggle("Ask for Face ID or Passcode", isOn: Binding { lock.isOn } set: { on in
                        // Turning it off needs the same proof as getting in.
                        Task { if on { lock.isOn = true } else if await lock.confirm(String(localized: "Turn off the lock")) { lock.isOn = false } }
                    })
                    .disabled(!lock.isPossible)
                } footer: {
                    Text("Keystone’s data on this iPhone is encrypted while the iPhone is locked, and isn’t part of its backup.")
                }
                Section {
                    Button("Disconnect This iPhone", role: .destructive) { disconnecting = true }
                } footer: {
                    Text("Deletes everything of Keystone from this iPhone. The Mac keeps its data.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Disconnect This iPhone?", isPresented: $disconnecting, titleVisibility: .visible) {
                Button("Disconnect and Delete", role: .destructive) { store.unpair() }
            } message: {
                if store.waiting.isEmpty { Text("Everything of Keystone is deleted from this iPhone.") }
                else { Text("\(store.waiting.count) not sent to the Mac yet would be lost.") }
            }
        }
    }
}
