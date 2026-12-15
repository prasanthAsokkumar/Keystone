import Foundation
import SwiftData
import KeystoneKit

/// One scan in the inbox with everything Keystone would do with it (S-068). Nothing is done before Approve.
struct MailItem: Identifiable, Equatable {
    let file: URL
    let hash: String
    var isReading = true
    /// Why the local AI couldn't read it.
    var problem: String?
    var reading = MailReading()
    /// How it is filed.
    var draft: DocumentDraft
    /// What the paper itself left open; the answer's doubts come and go with the choices below.
    var paperDoubts: [MailDoubt] = []

    /// A contract, date or warranty to add or update, or an insurance policy to keep.
    var record: RecordDraft?
    var policy: PaperRecord?
    var keepsRecord = true

    var task = ""
    var taskDue: Day?
    var addsTask = true

    /// The case it answers, by uuid.
    var matter: UUID?
    var answersCase = true
    var verdict = AnswerVerdict.unclear
    /// When the cancelled contract ends; nil for other cases.
    var end: Date?
    /// The end isn't in the letter: it is the one asked for, until the user picks one.
    var endIsGuess = false

    var id: String { file.path }

    init(file: URL) {
        self.file = file
        hash = DocumentFiler.hash(of: file) ?? ""
        draft = DocumentDraft(file: file)
    }

    var doubts: [MailDoubt] {
        var found = paperDoubts
        if matter != nil, answersCase {
            if verdict == .unclear { found.append(.answerUnclear) }
            if verdict == .confirmed, end != nil, endIsGuess { found.append(.notInPaper(.endDate)) }
        }
        return found
    }
    var isReady: Bool { !isReading && doubts.isEmpty }
}

extension MailDoubt {
    var text: String {
        switch self {
        case .notRead: String(localized: "Keystone couldn’t tell what this is. Choose Edit to say it yourself.")
        case .noAmount: String(localized: "No amount found on this bill.")
        case .notInPaper(.amount): String(localized: "The amount isn’t in the paper’s text. Check it.")
        case .notInPaper(.dueDate): String(localized: "The due date isn’t in the paper’s text. Check it.")
        case .notInPaper(.endDate): String(localized: "The end date isn’t in the paper’s text. Check it.")
        case .notInPaper(.taskDate): String(localized: "The task’s date isn’t in the paper’s text. Check it.")
        case .duplicate(let title): String(localized: "It looks like “\(title)”, which is already filed.")
        case .answerUnclear: String(localized: "It isn’t clear whether they say yes or no. Choose below.")
        case .severalCases: String(localized: "Several cases with this company are waiting. Check it’s the right one.")
        }
    }
}
