import SwiftUI

/// What the window shows while Keystone is locked (S-051): nothing of the household, one way back in.
struct LockView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label("Keystone Is Locked", systemImage: "lock.fill")
        } description: {
            Text(model.authenticator.usesTouchID ? "Use Touch ID or your Mac password to open it."
                                                  : "Use your Mac password to open it.")
        } actions: {
            Button(model.authenticator.usesTouchID ? "Unlock with Touch ID" : "Unlock") {
                Task { await model.unlock() }
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(model.isUnlocking)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
    }
}

extension View {
    /// Covers the window while locked: the content can't be seen, clicked or read by VoiceOver. The toolbar stays,
    /// with the window's buttons; `lock()` empties its search field.
    func lockable(_ model: AppModel) -> some View {
        self
            .allowsHitTesting(!model.isLocked)
            .accessibilityHidden(model.isLocked)
            .overlay { if model.isLocked { if model.settings.signInsOn { SignInView() } else { LockView() } } }
    }
}
