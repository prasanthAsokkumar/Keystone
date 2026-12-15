import Foundation

/// What was read from one scan in the inbox (S-068). Kept by the file's hash, so a paper is read only once.
public struct MailReading: Codable, Equatable, Sendable {
    /// The paper's words, as far as they matter for checking what was read.
    public var text: String
    public var bill: QrBill?
    /// The local AI's answers; nil while it is off or couldn't be reached.
    public var details: PaperDetails?
    public var ask: LetterAsk?

    public init(text: String = "", bill: QrBill? = nil, details: PaperDetails? = nil, ask: LetterAsk? = nil) {
        self.text = String(text.prefix(20_000))
        self.bill = bill
        self.details = details
        self.ask = ask
    }
}

/// What a letter wants from the household, and whether it answers one of its cases.
public struct LetterAsk: Codable, Equatable, Sendable {
    /// What to do, like "Return the signed form"; empty when the letter only informs.
    public var task: String
    public var taskDue: Day?
    /// The case it answers, by uuid.
    public var matter: UUID?
    public var verdict: AnswerVerdict
    /// The end they confirm for a contract.
    public var endDate: Day?

    public init(task: String = "", taskDue: Day? = nil, matter: UUID? = nil, verdict: AnswerVerdict = .unclear, endDate: Day? = nil) {
        self.task = task
        self.taskDue = taskDue
        self.matter = matter
        self.verdict = verdict
        self.endDate = endDate
    }
}

public enum AnswerVerdict: String, Codable, CaseIterable, Sendable {
    case confirmed, refused, unclear
}

/// An open case whose letter is out: what a paper in the inbox can be the answer to.
public struct OpenMatter: Equatable, Sendable {
    public var id: UUID
    public var recipient: String
    public var reference: String
    /// In English for the model: "Cancellation: Fitnessabonnement".
    public var about: String
    public var sentOn: Day

    public init(id: UUID, recipient: String, reference: String, about: String, sentOn: Day) {
        self.id = id
        self.recipient = recipient
        self.reference = reference
        self.about = about
        self.sentOn = sentOn
    }
}

/// Why a paper needs a look before it is approved.
public enum MailDoubt: Equatable, Hashable, Sendable {
    public enum Field: Sendable { case amount, dueDate, endDate, taskDate }
    /// Nothing could be read from it but its file name.
    case notRead
    /// A bill without an amount.
    case noAmount
    /// The AI gave it, but the paper's text doesn't show it.
    case notInPaper(Field)
    /// A paper already filed looks like the same one.
    case duplicate(title: String)
    /// It answers a case, but not clearly with yes or no.
    case answerUnclear
    /// Several cases with this company are waiting.
    case severalCases
}

/// The rules for papers in the inbox: what the paper itself must back up, since a model can misread.
public enum MailRules {
    // MARK: What the paper shows

    /// Whether the text shows this amount: "1'286.40", "1 286.40", "1286,40"; whole francs also as "286.–" or "286".
    public static func shows(_ amount: Decimal, in text: String) -> Bool {
        // Thousands separators go only between digits, so "12 286.40" in a table isn't glued to a number before it
        // unless three digits follow.
        let plain = text.replacingOccurrences(of: #"(?<=\d)['’‘ \x{00A0}\x{202F}](?=\d{3}(?!\d))"#, with: "", options: .regularExpression)
        let cents = NSDecimalNumber(decimal: (amount * 100).rounded(0)).intValue
        let whole = cents / 100, rest = cents % 100
        let decimals = String(format: "[.,]%02d", rest)
        let pattern = rest == 0 ? "(?<![\\d.,])\(whole)(?:\(decimals)|[.,]?[–—-]+)?(?![\\d]|[.,]\\d)" : "(?<![\\d.,])\(whole)\(decimals)(?!\\d)"
        return plain.range(of: pattern, options: .regularExpression) != nil
    }

    static let months = [
        ["januar", "january", "janvier", "gennaio", "jan"], ["februar", "february", "fevrier", "febbraio", "feb"],
        ["marz", "maerz", "march", "mars", "marzo", "mar"], ["april", "avril", "aprile", "apr"], ["mai", "may", "maggio"],
        ["juni", "june", "juin", "giugno", "jun"], ["juli", "july", "juillet", "luglio", "jul"],
        ["august", "aout", "agosto", "aug"], ["september", "septembre", "settembre", "sept", "sep"],
        ["oktober", "october", "octobre", "ottobre", "okt", "oct"], ["november", "novembre", "nov"],
        ["dezember", "december", "decembre", "dicembre", "dez", "dec"],
    ]

    /// Whether the text shows this day: "30.06.2027", "30.6.27", "2027-06-30", "30. Juni 2027", "30 juin 2027", "June 30, 2027".
    public static func shows(_ day: Day, in text: String) -> Bool {
        let plain = folded(text)
        if plain.contains(day.iso) { return true }
        let short = String(format: "%02d", day.year % 100)
        let number = "(?<!\\d)0?\(day.day)\\s?[./]\\s?0?\(day.month)\\s?[./]\\s?(?:\(day.year)|\(short))(?!\\d)"
        let names = months[day.month - 1].joined(separator: "|")
        let named = "(?<!\\d)0?\(day.day)(?:\\.|er|st|nd|rd|th)?\\s*(?:\(names))\\.?,?\\s*\(day.year)"
        let english = "(?:\(names))\\.?\\s+0?\(day.day)(?:st|nd|rd|th)?,?\\s+\(day.year)"
        return [number, named, english].contains { plain.range(of: $0, options: .regularExpression) != nil }
    }

    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
    }

    // MARK: Without the AI

    /// The company a paper comes from, among those the household already knows: the longest name in its first lines.
    public static func knownSender(in text: String, known: [String]) -> String? {
        let head = folded(String(text.prefix(800)))
        return known.map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count >= 3 }
            .filter { name in
                let pattern = "(?<![a-z0-9])" + NSRegularExpression.escapedPattern(for: folded(name)) + "(?![a-z0-9])"
                return head.range(of: pattern, options: .regularExpression) != nil
            }
            .max { $0.count < $1.count }
    }

    // MARK: Answers to cases

    /// The cases a paper can answer: sent before it, and from that company or quoting the case's number.
    public static func matters(sender: String, text: String, date: Day?, open: [OpenMatter]) -> [OpenMatter] {
        let found = open.filter { matter in
            if let date, date < matter.sentOn { return false }
            return quotes(matter.reference, in: text) || InsurancePapers.names(sender, insurer: matter.recipient)
                || DuplicateFinder.sameSender(sender, matter.recipient) || knownSender(in: text, known: [matter.recipient]) != nil
        }
        // The number settles which of several it is.
        let quoted = found.filter { quotes($0.reference, in: text) }
        return quoted.count == 1 ? quoted : found
    }

    static func quotes(_ reference: String, in text: String) -> Bool {
        let clean = { (value: String) in value.filter { $0.isLetter || $0.isNumber }.lowercased() }
        let number = clean(reference)
        return number.count >= 5 && clean(text).contains(number)
    }

    static let refusals = ["nicht akzeptieren", "nicht entsprechen", "nicht stattgeben", "nicht bestatigen", "nicht moglich", "nicht einverstanden",
        "ablehnen", "abgelehnt", "lehnen wir", "zuruckweisen", "zu spat", "verspatet", "nicht fristgerecht",
        "ne pouvons pas", "pas possible", "refuse", "refusons", "hors delai", "trop tard",
        "cannot", "can not", "unable to", "not possible", "decline", "reject", "too late"]
    static let confirmations = ["bestatigen", "bestatigung", "gutgeschrieben", "gutschrift", "einverstanden", "stattgegeben", "genehmigt", "bewilligt",
        "confirmons", "confirmation", "accordons", "acceptons", "confirm", "agree", "approved", "accept"]

    /// Yes, no or unclear by the letter's words alone. Words of refusal next to words of confirmation are unclear.
    public static func verdict(text: String) -> AnswerVerdict {
        let plain = folded(text).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let no = refusals.contains { plain.contains($0) }
        // "nicht bestätigen" also contains "bestätigen": take the refusals out before looking for a yes.
        let rest = refusals.reduce(plain) { $0.replacingOccurrences(of: $1, with: " ") }
        let yes = confirmations.contains { rest.contains($0) }
        return yes == no ? .unclear : yes ? .confirmed : .refused
    }

    /// The AI's verdict counts only when the letter's words don't say the opposite; a mistaken yes would end a policy.
    public static func verdict(ai: AnswerVerdict?, text: String) -> AnswerVerdict {
        let words = verdict(text: text)
        guard let ai else { return words }
        if ai == .confirmed { return words == .confirmed ? .confirmed : .unclear }
        if ai == .refused, words == .confirmed { return .unclear }
        return ai
    }

    /// The task a letter really gives. A letter answering a case mostly wants nothing, but models invent a chore for it
    /// ("Confirm the cancellation"): there it counts only with a day of its own that the letter shows.
    public static func task(_ ask: LetterAsk?, text: String) -> (title: String, due: Day?)? {
        guard let ask, !ask.task.isEmpty else { return nil }
        if ask.matter != nil {
            guard let due = ask.taskDue, due != ask.endDate, shows(due, in: text) else { return nil }
        }
        return (ask.task, ask.taskDue)
    }

    /// The record a paper may become. Models see contracts everywhere: in a garage's invoice, in the confirmation that
    /// one has ended. So the paper's own type must fit, and an answer to a case never starts a new record.
    public static func record(_ details: PaperDetails?, answersCase: Bool) -> PaperRecord? {
        guard let record = details?.record, !answersCase else { return nil }
        let kind = details?.kind ?? .other
        let fits = switch record.kind {
        case .contract: kind == .contract
        case .insurance: !kind.isPayable && kind != .payslip
        case .warranty: kind.isPayable || kind == .other
        // "Other" dates are letters with a deadline, which become tasks.
        case .date: record.endDate != nil && ![nil, .other].contains(RecordPapers.dateKind(record.subkind))
        }
        return fits ? record : nil
    }

    // MARK: Doubts

    /// Everything to check before approving; none means the paper is ready.
    public static func doubts(_ reading: MailReading, kind: DocumentKind, amount: Decimal?, dueDate: Day?, duplicate: String?) -> [MailDoubt] {
        var found: [MailDoubt] = []
        if reading.details == nil, reading.bill == nil { found.append(.notRead) }
        if let duplicate { found.append(.duplicate(title: duplicate)) }
        if kind.isPayable {
            if (amount ?? 0) <= 0 { found.append(.noAmount) }
            // A QR-bill's figures are exact; the model's must stand on the paper.
            else if reading.bill?.amount == nil, let amount, !shows(amount, in: reading.text) { found.append(.notInPaper(.amount)) }
            if reading.bill?.dueDate == nil, let dueDate, !shows(dueDate, in: reading.text) { found.append(.notInPaper(.dueDate)) }
        }
        return found
    }
}

extension PaperAI {
    /// What a letter asks for, and which of the waiting matters it answers (S-068).
    public static func ask(_ document: AIDocument, with model: some AIModel, today: Day, language: String,
                           matters: [OpenMatter]) async throws -> LetterAsk {
        let answer = try await model.answer(instructions: askInstructions(today: today, language: language, matters: matters),
                                            document: document, request: "What does this letter ask the household to do?", schema: askSchema)
        return try parseAsk(answer, matters: matters)
    }

    static func askInstructions(today: Day, language: String, matters: [OpenMatter]) -> String {
        let waiting = matters.enumerated().map { "  \($0 + 1). \($1.about), letter to \($1.recipient) of \($1.sentOn.iso)" }.joined(separator: "\n")
        return """
            You read letters for a household and say what they must do. Letters may be in German, French, Italian or English.
            Today is \(today.iso).

            - task: the one thing the household itself must do because of this letter, as a short instruction of 2 to 8
              words in \(language), e.g. "Return the signed form" or "Send the missing receipts". Leave it empty if the
              letter only informs, confirms or advertises, or only asks to pay a bill.
            - task_due: the last day for it as YYYY-MM-DD, otherwise empty. Only a day the letter gives.
            - matter: \(matters.isEmpty ? "always 0." : """
            the number of the matter below this letter answers, or 0 if it answers none:
            \(waiting)
            """)
            - verdict: for a matter, "confirmed" if they confirm or agree to what was asked, "refused" if they say no or
              only partly agree, otherwise "unclear". Without a matter "unclear".
            - end_date: the day on which they confirm the contract or policy ends (YYYY-MM-DD), otherwise empty.
            """
    }

    static let askSchema: [String: JSONValue] = [
        "type": "object",
        "properties": .object([
            "task": .object(["type": "string"]),
            "task_due": .object(["type": "string"]),
            "matter": .object(["type": "number"]),
            "verdict": .object(["type": "string", "enum": .array(AnswerVerdict.allCases.map { .string($0.rawValue) })]),
            "end_date": .object(["type": "string"]),
        ]),
        "required": .array(["task", "task_due", "matter", "verdict", "end_date"]),
    ]

    public static func parseAsk(_ json: String, matters: [OpenMatter]) throws -> LetterAsk {
        let answer = try object(json)
        let number = positive(answer["matter"]).map { NSDecimalNumber(decimal: $0).intValue } ?? 0
        return LetterAsk(task: limited(text(answer["task"])), taskDue: day(answer["task_due"]),
                         matter: matters.indices.contains(number - 1) ? matters[number - 1].id : nil,
                         verdict: AnswerVerdict(rawValue: text(answer["verdict"]).lowercased()) ?? .unclear, endDate: day(answer["end_date"]))
    }
}
