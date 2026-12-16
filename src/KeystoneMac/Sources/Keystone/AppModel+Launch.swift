import Foundation
import SwiftUI

/// How Keystone was started: as itself, for the self-test, or to take snapshots. Read once from the command line and
/// the environment, so the checks aren't repeated wherever something starts.
enum LaunchMode {
    case normal, selfTest, snapshot

    static var current: LaunchMode {
        if SelfTest.requested { return .selfTest }
        if let dir = ProcessInfo.processInfo.environment["APP_SNAPSHOT"], !dir.isEmpty { return .snapshot }
        return .normal
    }
}

extension AppModel {
    /// Everything Keystone starts when its window opens, and what each mode leaves out. A new background watcher
    /// gets one line here.
    func start(_ mode: LaunchMode = .current, openSettings: OpenSettingsAction) {
        SeedData.insertIfRequested(into: self)
        // The self-test and snapshots never offer the earlier app's data.
        if mode == .normal {
            offerImportIfFirstLaunch()
            Task { await addEarlierOnce() }
        }
        readTexts()
        scheduleReminders(after: .zero)
        saveNotesWhenQuitting()
        // The self-test drives these itself; timers would race its checks on the same store and folders.
        if mode != .selfTest {
            watchCalendar()
            watchBackups()
            watchInbox()
        }
        // Snapshots never go online; the self-test fetches from a fake feed itself.
        if mode == .normal {
            watchPrices()
            servePhones()
            PhoneTesting.pairIfRequested(self)
        }
        // The lock follows the real Mac only for the real store: test and snapshot stores never ask for Touch ID.
        if !Store.isOverridden {
            watchForScreenLock()
            lockAtLaunch()
        }
        switch mode {
        case .selfTest: SelfTest.runIfRequested(model: self)
        case .snapshot: Snapshot.runIfRequested(model: self, openSettings: openSettings)
        case .normal: break
        }
    }
}
