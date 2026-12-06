import SwiftData
import SwiftUI
import KeystoneKit

/// Settings ▸ Backup & Lock: daily backups with restore (S-052) and the app lock (S-051).
struct BackupLockSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var settings: [HouseholdSettings]
    @State private var refused = false
    @State private var restoring: URL?

    var body: some View {
        BackupSection(restoring: $restoring)
            .confirmationDialog(restoreQuestion, isPresented: Binding { restoring != nil } set: { if !$0 { restoring = nil } }) {
                Button("Restore and Restart") { if let restoring { model.restore(restoring) } }
                Button("Cancel", role: .cancel) { restoring = nil }
            } message: {
                Text("Keystone first saves a backup of your data as it is now, so you can go back to it. Documents in the documents folder aren’t changed.")
            }
        lockSection
    }

    private var restoreQuestion: String {
        guard let restoring, let date = Backups.date(of: restoring.lastPathComponent) else { return "" }
        return String(localized: "Restore the backup of \(BackupSection.when(date))?")
    }

    @ViewBuilder
    private var lockSection: some View {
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

/// The daily backup: where it goes, when the last one was made, Back Up Now, Show in Finder and Restore.
private struct BackupSection: View {
    @Environment(AppModel.self) private var model
    @Binding var restoring: URL?

    var body: some View {
        let _ = model.backupVersion
        let backups = model.backups
        Section {
            LabeledContent("Last Backup") {
                Text(backups.first.map { Self.when($0.date) } ?? String(localized: "None yet"))
            }
            if let error = model.backupError {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Tone.warning)
            }
            HStack {
                Button("Back Up Now") { Task { await model.backUpNow() } }
                    .disabled(model.isBackingUp)
                Button("Show in Finder") { model.showBackupsInFinder() }
                Spacer()
                Menu("Restore…") {
                    ForEach(backups, id: \.url) { backup in
                        Button(Self.when(backup.date)) { restoring = backup.url }
                    }
                }
                .fixedSize()
                .disabled(backups.isEmpty)
            }
        } header: {
            Text("Backup")
        } footer: {
            Text("Once a day Keystone saves a copy of its data in \(model.backupsFolder.path(percentEncoded: false)) and keeps the last \(Backups.kept).")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    /// "Today at 09:30", or "5 Dec 2026 at 09:30".
    static func when(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(date) ? String(localized: "Today at \(time)")
            : String(localized: "\(Formats.date(Day(date))) at \(time)")
    }
}
