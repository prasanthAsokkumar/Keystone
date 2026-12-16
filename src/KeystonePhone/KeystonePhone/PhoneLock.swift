import LocalAuthentication
import SwiftUI

/// Face ID, Touch ID or the phone's passcode before anything shows, each time Keystone comes back.
@Observable
final class PhoneLock {
    private(set) var isLocked = true
    private var isAsking = false
    /// Asked by itself once per return; after Cancel only the Unlock button asks, or the question would come back forever.
    private var asksByItself = true

    var isOn: Bool {
        get { access(keyPath: \.isOn); return !UserDefaults.standard.bool(forKey: "lockOff") }
        set { withMutation(keyPath: \.isOn) { UserDefaults.standard.set(!newValue, forKey: "lockOff") } }
    }

    /// A phone without a passcode has nothing to ask for.
    var isPossible: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }

    func lock() { isLocked = true; asksByItself = true }

    func unlockOnReturn() async {
        guard asksByItself else { return }
        asksByItself = false
        await unlock()
    }

    func justPaired() { isLocked = false }

    func unlock() async {
        guard isLocked, !isAsking else { return }
        guard isOn, isPossible else { isLocked = false; return }
        isAsking = true
        defer { isAsking = false }
        if await confirm(String(localized: "Open Keystone")) { isLocked = false }
    }

    func confirm(_ reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

extension View {
    /// Hides the household's data while locked and in the app switcher. A sheet lies above the page's cover, so every
    /// sheet needs its own.
    func coveredWhenLocked() -> some View { modifier(CoveredWhenLocked()) }
}

private struct CoveredWhenLocked: ViewModifier {
    @Environment(PhoneLock.self) private var lock
    @Environment(PhoneStore.self) private var store
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        let isCovered = store.isPaired && (lock.isLocked || phase == .background || (lock.isOn && phase == .inactive))
        content
            .accessibilityHidden(isCovered)
            .overlay { if isCovered { LockCover().ignoresSafeArea() } }
    }
}

struct LockCover: View {
    @Environment(PhoneLock.self) private var lock
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(.secondary)
            if phase == .active {
                Button("Unlock") { Task { await lock.unlock() } }.buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}
