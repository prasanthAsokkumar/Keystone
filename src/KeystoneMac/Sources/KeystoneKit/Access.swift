import CommonCrypto
import Foundation

/// What someone may do in Keystone (S-071). The Mac's owner is always an admin, with Touch ID or the Mac's password.
public enum AccessRole: String, Codable, CaseIterable, Sendable {
    /// Can't sign in.
    case none
    /// Sees and changes only their own things.
    case member
    /// Sees and changes everything, with a code of their own.
    case admin
}

/// The code a household member signs in with. Only a salted, slow hash of it is kept.
public enum AccessCode {
    public static let minimumLength = 6
    static let rounds: UInt32 = 310_000
    private static let length = 32

    public static func isLongEnough(_ code: String) -> Bool { code.count >= minimumLength }

    public static func newSalt() -> Data { Data((0..<16).map { _ in UInt8.random(in: .min ... .max) }) }

    /// PBKDF2-SHA256; empty when it can't be computed, which never matches anything.
    public static func hash(_ code: String, salt: Data) -> Data {
        // The same letters typed on another keyboard may be composed differently.
        let password = Array(code.precomposedStringWithCanonicalMapping.utf8).map { CChar(bitPattern: $0) }
        let salt = Array(salt)
        var out = [UInt8](repeating: 0, count: length)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.count, salt, salt.count,
                                          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &out, out.count)
        return status == kCCSuccess ? Data(out) : Data()
    }

    public static func matches(_ code: String, salt: Data, hash stored: Data) -> Bool {
        guard !salt.isEmpty, stored.count == length else { return false }
        let tried = hash(code, salt: salt)
        guard tried.count == stored.count else { return false }
        // Compares every byte, so the time taken says nothing about how much was right.
        return zip(tried, stored).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

/// Guessing a code gets slow: after five wrong ones in a row comes a wait, twice as long each time, up to an hour.
public enum AccessAttempts {
    public static let free = 5

    public static func wait(afterFailures count: Int) -> TimeInterval {
        guard count >= free else { return 0 }
        return min(30 * pow(2, Double(min(count - free, 10))), 3600)
    }
}

/// Whether someone signed in may see a thing: an admin (nil) everything, a member only what is theirs. Shared things,
/// which belong to nobody, are the admin's.
public enum Access {
    public static func allows<ID: Equatable>(owner: ID?, signedIn: ID?) -> Bool {
        guard let signedIn else { return true }
        return owner == signedIn
    }
}
