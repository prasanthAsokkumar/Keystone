import AppKit
import Foundation
import LocalAuthentication

/// Who may open Keystone (S-051). `MacAuthenticator` asks for Touch ID or the Mac's password; test and snapshot
/// stores get `MemoryAuthenticator`, which never shows a prompt.
@MainActor
protocol Authenticator: AnyObject {
    /// Touch ID or a password can be asked for on this Mac.
    var isAvailable: Bool { get }
    var usesTouchID: Bool { get }
    func authenticate(reason: String) async -> Bool
}

@MainActor
final class MacAuthenticator: Authenticator {
    var isAvailable: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }

    var usesTouchID: Bool {
        let context = LAContext()
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) && context.biometryType == .touchID
    }

    func authenticate(reason: String) async -> Bool {
        // Touch ID, or the Mac's password when there is none or it fails.
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

@MainActor
final class MemoryAuthenticator: Authenticator {
    var answer = true
    var asked = 0
    var isAvailable: Bool { true }
    var usesTouchID: Bool { true }
    func authenticate(reason: String) async -> Bool {
        asked += 1
        return answer
    }
}
