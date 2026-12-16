import Foundation
import Testing
@testable import KeystoneKit

struct AccessTests {
    @Test func membersSeeOnlyTheirOwnThings() {
        #expect(Access.allows(owner: 1, signedIn: 1))
        #expect(!Access.allows(owner: 2, signedIn: 1))
        #expect(!Access.allows(owner: nil, signedIn: 1), "shared things are the admin's")
        #expect(Access.allows(owner: 2, signedIn: nil))
        #expect(Access.allows(owner: Int?.none, signedIn: nil))
    }

    @Test func onlyTheRightCodeMatches() {
        let salt = AccessCode.newSalt()
        let hash = AccessCode.hash("selftest-code", salt: salt)
        #expect(hash.count == 32)
        #expect(AccessCode.matches("selftest-code", salt: salt, hash: hash))
        #expect(!AccessCode.matches("selftest-codf", salt: salt, hash: hash))
        #expect(!AccessCode.matches("", salt: salt, hash: hash))
        #expect(!AccessCode.matches("selftest-code", salt: AccessCode.newSalt(), hash: hash))
    }

    @Test func noCodeSetNeverMatches() {
        #expect(!AccessCode.matches("", salt: Data(), hash: Data()))
        #expect(!AccessCode.matches("anything", salt: AccessCode.newSalt(), hash: Data()))
    }

    @Test func composedLettersAreTheSameCode() {
        let salt = AccessCode.newSalt()
        #expect(AccessCode.matches("Zu\u{308}rich", salt: salt, hash: AccessCode.hash("Z\u{fc}rich", salt: salt)))
    }

    @Test func wrongCodesHaveToWait() {
        #expect(AccessAttempts.wait(afterFailures: 4) == 0)
        #expect(AccessAttempts.wait(afterFailures: 5) == 30)
        #expect(AccessAttempts.wait(afterFailures: 6) == 60)
        #expect(AccessAttempts.wait(afterFailures: 50) == 3600)
    }
}
