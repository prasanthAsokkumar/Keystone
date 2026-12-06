import Foundation
import SwiftData
import KeystoneKit

/// M5's checks, one block per story, after M4's.
extension SelfTest {
    static func runM5(_ model: AppModel) async {
        await runLock(model)
    }

    /// S-051 The app lock, with the in-memory authenticator (no prompt).
    static func runLock(_ model: AppModel) async {
        guard let touch = model.authenticator as? MemoryAuthenticator else {
            check("S-051 the self-test uses the in-memory authenticator", false)
            return
        }
        model.lock()
        check("S-051 ⌘L does nothing while the lock is off", !model.isLocked)
        touch.answer = false
        let refused = await model.setLock(on: true)
        check("S-051 the lock stays off when Touch ID isn't confirmed", !refused && !model.isLockOn)
        touch.answer = true
        _ = await model.setLock(on: true)
        model.statementReview = StatementReview(fileName: "Selftest.csv", rows: [])
        model.lock()
        check("S-051 ⌘L locks and closes open sheets", model.isLocked && model.statementReview == nil)
        let documents = model.fetch(Document.self).count
        let file = FileManager.default.temporaryDirectory.appending(path: "keystone-selftest-locked.pdf")
        try? Data("selftest locked drop".utf8).write(to: file)
        model.closeForms()
        model.receive(files: [file])
        check("S-051 drops are refused while locked", !model.isFormOpen && model.bulkImport == nil
              && model.fetch(Document.self).count == documents)
        touch.answer = false
        await model.unlock()
        check("S-051 a failed Touch ID keeps it locked", model.isLocked)
        touch.answer = true
        let asked = touch.asked
        await model.unlock()
        check("S-051 Touch ID opens it", !model.isLocked && touch.asked == asked + 1)
        _ = await model.setLock(on: false)
        model.lock()
        check("S-051 with the lock off again, nothing locks", !model.isLocked && !model.isLockOn)
    }
}
