import SwiftData
import SwiftUI

/// Settings ▸ Backup & Lock: the app lock (S-051); daily backups join with S-052.
struct BackupLockSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var settings: [HouseholdSettings]
    @State private var refused = false

    var body: some View {
        let on = settings.first?.lockOn ?? false
        Section {
            Toggle(isOn: Binding(get: { on }, set: { value in
                Task { refused = !(await model.setLock(on: value)) }
            })) {
                Text("Lock Keystone")
                Text(model.authenticator.usesTouchID
                     ? "Ask for Touch ID or your Mac password when Keystone opens, when the Mac locks or sleeps, and with ⌘L."
                     : "Ask for your Mac password when Keystone opens, when the Mac locks or sleeps, and with ⌘L.")
            }
            .disabled(!model.authenticator.isAvailable)
            if refused {
                Label("The lock stays off: Touch ID or your password wasn’t confirmed.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Tone.warning)
            } else if !model.authenticator.isAvailable {
                Label("This Mac has no password or Touch ID to ask for.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Tone.warning)
            }
        } header: {
            Text("App Lock")
        }
    }
}
