import AppKit
import Foundation
import KeystoneKit

/// The app lock (S-051): when it's on, Keystone starts locked and locks when the Mac locks its screen or goes to
/// sleep, or with ⌘L. Leaving the app doesn't lock it, so Keystone's own prompts and open panels never do.
extension AppModel {
    var isLockOn: Bool { settings.lockOn || settings.signInsOn }

    /// Turns the lock on (after a first Touch ID check, so nobody turns on a lock they can't open) or off.
    @discardableResult
    func setLock(on: Bool) async -> Bool {
        if on {
            guard authenticator.isAvailable,
                  await authenticator.authenticate(reason: String(localized: "turn on the app lock")) else { return false }
        }
        settings.lockOn = on
        save()
        return true
    }

    /// Window ▸ Lock Keystone (⌘L), and the Mac locking or sleeping. Sheets close, so nothing shows past the lock.
    func lock() {
        guard isLockOn, !isLocked else { return }
        closeSheets()
        if settings.signInsOn { clearSession() }
        isLocked = true
    }

    /// Closes every sheet and open panel, and empties the search.
    func closeSheets() {
        bulkImport = nil
        statementReview = nil
        accountSheet = nil
        showImport = false
        if phoneSignIn != nil || phonePairing != nil { endPairing() }
        pickingDocuments = false
        pickingStatement = false
        searchText = ""
        noteSearch = ""
    }

    /// Asks for Touch ID or the Mac's password; one prompt at a time.
    func unlock() async {
        guard isLocked, !isUnlocking else { return }
        isUnlocking = true
        defer { isUnlocking = false }
        if await authenticator.authenticate(reason: String(localized: "open Keystone")) {
            // With sign-ins on, whoever confirms as the Mac's owner is an admin (S-071).
            if settings.signInsOn { begin(nil) } else { isLocked = false }
        }
    }

    /// At launch: locked when the lock is on, with the prompt shown at once.
    func lockAtLaunch() {
        guard isLockOn else { return }
        isLocked = true
        // With sign-ins on, the person says first who they are.
        if !settings.signInsOn { Task { await unlock() } }
    }

    /// Locks when macOS locks the screen or the Mac or its display goes to sleep.
    func watchForScreenLock() {
        guard lockObservers.isEmpty else { return }
        let lockNow: @Sendable (Notification) -> Void = { [weak self] _ in Task { @MainActor in self?.lock() } }
        lockObservers.append(DistributedNotificationCenter.default()
            .addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main, using: lockNow))
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
            lockObservers.append(workspace.addObserver(forName: name, object: nil, queue: .main, using: lockNow))
        }
    }
}
