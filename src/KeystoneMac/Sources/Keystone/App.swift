import AppKit
import SwiftData
import SwiftUI
import KeystoneKit

// Keystone
//   Keystone                      the app
//   APP_STORE=<file> Keystone     use another database (tests, experiments)
//   APP_SNAPSHOT=<dir> Keystone   save a PNG of every sidebar page and Settings tab in light and dark mode, then quit
//   APP_SEED=1 Keystone           fill an empty /tmp store with the made-up Meier household (tools/snap.sh)
//   APP_EARLIER_DB=<file>         read this Earlier Keystone database instead of the real one (tests)
//   Keystone --selftest           run the self-test on a /tmp store and quit with 0 or 1 (tools/selftest.sh)
//   APP_ACCENT=<id> Keystone      run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 Keystone           draw the 8 pt grid and the layout probes over the window

@main
struct KeystoneApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel(container: Store.makeContainer())

    var body: some Scene {
        Window("Keystone", id: "main") {
            ContentView()
                .environment(model)
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: Layout.windowMinWidth, minHeight: Layout.windowMinHeight)
        }
        .modelContainer(model.container)
        .defaultSize(width: 1240, height: 780)
        .windowToolbarStyle(.unified)
        .commands { KeystoneCommands(model: model) }

        Settings {
            SettingsView()
                .environment(model)
                .themed()
        }
        .modelContainer(model.container)
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Started from a terminal, the process is not a foreground app yet.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// The self-test's result becomes the exit code, after a normal quit.
    func applicationWillTerminate(_ notification: Notification) {
        if SelfTest.requested { exit(SelfTest.exitCode) }
    }
}

/// Where the data lives: ~/Library/Application Support/KeystoneMac/Keystone.store (apart from the earlier Keystone's Application Support/Keystone)
enum Store {
    /// True when APP_STORE points somewhere else (tests, snapshots, seed data).
    static var isOverridden: Bool {
        !(ProcessInfo.processInfo.environment["APP_STORE"] ?? "").isEmpty
    }

    static var url: URL {
        if let path = ProcessInfo.processInfo.environment["APP_STORE"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        let dir = URL.applicationSupportDirectory.appending(path: "KeystoneMac", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "Keystone.store")
    }

    /// Every model kept in the database. New fields need defaults so existing stores keep loading.
    static let models: [any PersistentModel.Type] = [
        Member.self, Account.self, Entry.self, HouseholdSettings.self, Document.self, Instalment.self, InsurancePolicy.self,
        Contract.self, ImportantDate.self, Warranty.self, Debt.self, DebtPayment.self,
        Asset.self, AssetValue.self, AssetUnit.self, PensionAccount.self, PensionStatement.self, SavingsGoal.self, Medicine.self, Employment.self, TaskItem.self, Appointment.self, Note.self, HandledCase.self, PhoneDevice.self, ShoppingItem.self,
    ]

    /// Where documents are filed. Test and snapshot runs use a folder next to their /tmp store, never ~/Documents.
    static func documentsRoot(setting: String) -> URL {
        if let path = ProcessInfo.processInfo.environment["APP_DOCUMENTS"], !path.isEmpty { return URL(fileURLWithPath: path) }
        // Switching the folder is tested too (S-069), but only ever between temporary folders.
        let isTemporary = ["/tmp/", "/private/tmp/", FileManager.default.temporaryDirectory.path].contains { setting.hasPrefix($0) }
        if isOverridden, !isTemporary { return url.deletingLastPathComponent().appending(path: url.deletingPathExtension().lastPathComponent + "-documents") }
        return setting.isEmpty ? DocumentFiler.defaultRoot() : URL(fileURLWithPath: setting)
    }

    static func makeContainer() -> ModelContainer {
        // Restore… (S-052) left a note: put the chosen backup in place before the database opens.
        Backups.applyPending(to: url)
        do {
            return try ModelContainer(for: Schema(models), configurations: ModelConfiguration(url: url))
        } catch {
            fatalError("Could not open the database at \(url.path): \(error)")
        }
    }
}
