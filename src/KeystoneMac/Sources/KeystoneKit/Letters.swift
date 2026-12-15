import Foundation

/// The languages letters are written in: a letter goes out in the recipient's language, whatever the app speaks.
public enum LetterLanguage: String, Codable, CaseIterable, Sendable {
    case german = "de", french = "fr", english = "en"
}

/// Everything a letter needs, as plain values.
public struct LetterFacts: Equatable, Sendable {
    public var kind: CaseKind
    /// Policy, customer or invoice number.
    public var reference = ""
    /// What it is about: "Basic health insurance", "Mobile", the bill's title, the item bought.
    public var subject = ""
    /// The person it concerns when they don't sign themselves (a child's insurance).
    public var concerns = ""
    /// The day the contract should end, the bill's date, the purchase date or the day the deadline is moved to.
    public var date: Day?
    public var amount: Decimal?
    /// The reason or the defect, in the writer's own words.
    public var details = ""
    /// Instalments asked for, and the first one's date.
    public var parts = 3
    /// Money already paid that should come back (a repair the warranty covered, a double charge), and when.
    public var paid: Decimal?
    public var paidOn: Day?
    public var signer = ""
    /// Set when this letter chases an answer: the day the first one was sent.
    public var firstSent: Day?

    public init(kind: CaseKind) { self.kind = kind }
}

public struct LetterText: Equatable, Sendable {
    public var subject: String
    public var body: String

    public init(subject: String, body: String) {
        self.subject = subject
        self.body = body
    }
}

/// Writes the letter of a case (S-066). Short and polite, asking for a written answer. A guide, not legal advice.
public enum Letters {
    public static func write(_ facts: LetterFacts, in language: LetterLanguage) -> LetterText {
        let words = Words(language)
        let subject = words.subject(facts)
        let middle = facts.firstSent.map { words.chase(facts, sent: $0) } ?? words.request(facts)
        let body = ([words.greeting] + middle + [words.closing]).joined(separator: "\n\n")
            + "\n\n\n\n" + facts.signer
        return LetterText(subject: subject, body: body)
    }

    /// "14 December 2026" in the letter's language.
    public static func date(_ day: Day, in language: LetterLanguage) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: ["de": "de_CH", "fr": "fr_CH", "en": "en_GB"][language.rawValue]!)
        formatter.dateFormat = language == .german ? "d. MMMM yyyy" : "d MMMM yyyy"
        return formatter.string(from: day.date())
    }

    /// "Registered" above the recipient, as the post and offices expect it.
    public static func registered(_ language: LetterLanguage) -> String {
        switch language {
        case .german: "Einschreiben"
        case .french: "Recommandé"
        case .english: "Registered"
        }
    }
}

private struct Words {
    let language: LetterLanguage
    init(_ language: LetterLanguage) { self.language = language }

    private func say(_ german: String, _ french: String, _ english: String) -> String {
        switch language {
        case .german: german
        case .french: french
        case .english: english
        }
    }
    private func day(_ day: Day) -> String { Letters.date(day, in: language) }
    private func chf(_ amount: Decimal) -> String { Money.text(amount, cents: true) }

    var greeting: String { say("Sehr geehrte Damen und Herren", "Madame, Monsieur,", "Dear Sir or Madam") }
    var closing: String {
        say("Freundliche Grüsse", "Veuillez agréer, Madame, Monsieur, mes salutations distinguées.", "Yours faithfully")
    }

    func subject(_ f: LetterFacts) -> String {
        let what: String = switch f.kind {
        case .cancelPolicy, .cancelContract: say("Kündigung", "Résiliation", "Cancellation")
        case .disputeBill: say("Rückfrage zur Rechnung", "Contestation de facture", "Query about a bill")
        case .instalments: say("Gesuch um Ratenzahlung", "Demande de paiement échelonné", "Request to pay in instalments")
        case .warrantyClaim: say("Mängelrüge", "Avis de défaut", "Notice of defect")
        case .refund: say("Rückforderung", "Demande de remboursement", "Request for a refund")
        case .taxExtension: say("Fristverlängerung für die Steuererklärung", "Prolongation du délai pour la déclaration d’impôt",
                                "More time for the tax return")
        }
        let prefix = f.firstSent == nil ? "" : say("Erinnerung: ", "Rappel : ", "Reminder: ")
        let about = [f.subject, f.reference.isEmpty ? "" : say("Nr. ", "n° ", "no. ") + f.reference].filter { !$0.isEmpty }
        return prefix + ([what] + about).joined(separator: ", ")
    }

    func request(_ f: LetterFacts) -> [String] {
        var lines: [String] = []
        let own = f.details.trimmingCharacters(in: .whitespacesAndNewlines)
        switch f.kind {
        case .cancelPolicy, .cancelContract:
            let policy = f.kind == .cancelPolicy
            let what = policy ? say("die oben erwähnte Versicherung", "l’assurance mentionnée ci-dessus", "the insurance named above")
                : say("den oben erwähnten Vertrag", "le contrat mentionné ci-dessus", "the contract named above")
            let whom = f.concerns.isEmpty ? "" : say(" für \(f.concerns)", " pour \(f.concerns)", " for \(f.concerns)")
            if let end = f.date {
                lines.append(say("Hiermit kündige ich \(what)\(whom) fristgerecht per \(day(end)), eventualiter auf den nächstmöglichen Termin.",
                                 "Par la présente, je résilie \(what)\(whom) dans les délais pour le \(day(end)), subsidiairement pour la prochaine échéance possible.",
                                 "I hereby give notice to end \(what)\(whom) on \(day(end)) or, failing that, on the next possible date."))
            } else {
                lines.append(say("Hiermit kündige ich \(what)\(whom) auf den nächstmöglichen Termin.",
                                 "Par la présente, je résilie \(what)\(whom) pour la prochaine échéance possible.",
                                 "I hereby give notice to end \(what)\(whom) on the next possible date."))
            }
            if !own.isEmpty { lines.append(own) }
            lines.append(say("Bitte bestätigen Sie mir die Kündigung und das Vertragsende schriftlich.",
                             "Je vous prie de me confirmer par écrit la résiliation et la date de fin.",
                             "Please confirm the cancellation and the end date to me in writing."))
        case .disputeBill:
            let dated = f.date.map { say(" vom \(day($0))", " du \(day($0))", " of \(day($0))") } ?? ""
            let over = f.amount.map { say(" über \(chf($0))", " de \(chf($0))", " for \(chf($0))") } ?? ""
            lines.append(say("Ich habe Ihre Rechnung\(dated)\(over) erhalten und bin damit nicht einverstanden.",
                             "J’ai reçu votre facture\(dated)\(over) et je ne suis pas d’accord avec celle-ci.",
                             "I have received your bill\(dated)\(over) and do not agree with it."))
            if !own.isEmpty { lines.append(own) }
            lines.append(say("Bitte prüfen Sie die Rechnung und senden Sie mir eine korrigierte Fassung oder eine detaillierte Begründung. Bis dahin bitte ich Sie, auf Mahnungen zu verzichten.",
                             "Je vous prie de la vérifier et de m’envoyer une version corrigée ou une justification détaillée. D’ici là, merci de renoncer à tout rappel.",
                             "Please check it and send me a corrected bill or a detailed explanation. Until then, please do not send payment reminders."))
        case .instalments:
            let dated = f.date.map { say(" vom \(day($0))", " du \(day($0))", " of \(day($0))") } ?? ""
            let over = f.amount.map { say(" über \(chf($0))", " de \(chf($0))", " for \(chf($0))") } ?? ""
            lines.append(say("Ihre Rechnung\(dated)\(over) kann ich leider nicht auf einmal bezahlen.",
                             "Je ne peux malheureusement pas payer votre facture\(dated)\(over) en une seule fois.",
                             "Unfortunately I cannot pay your bill\(dated)\(over) all at once."))
            if !own.isEmpty { lines.append(own) }
            let first = f.paidOn.map { say(", die erste per \(day($0))", ", la première le \(day($0))", ", the first on \(day($0))") } ?? ""
            lines.append(say("Ich schlage vor, den Betrag in \(f.parts) monatlichen Raten zu bezahlen\(first).",
                             "Je vous propose de régler ce montant en \(f.parts) mensualités\(first).",
                             "I suggest paying the amount in \(f.parts) monthly instalments\(first)."))
            lines.append(say("Bitte bestätigen Sie mir diese Vereinbarung schriftlich.",
                             "Je vous prie de me confirmer cet arrangement par écrit.",
                             "Please confirm this arrangement to me in writing."))
        case .warrantyClaim:
            let bought = f.date.map { say(" am \(day($0))", " le \(day($0))", " on \(day($0))") } ?? ""
            lines.append(say("Ich habe bei Ihnen\(bought) folgenden Artikel gekauft: \(f.subject). Er weist einen Mangel auf, den ich Ihnen hiermit melde.",
                             "J’ai acheté chez vous\(bought) l’article suivant : \(f.subject). Il présente un défaut que je vous signale par la présente.",
                             "I bought the following item from you\(bought): \(f.subject). It has a defect, which I am reporting to you with this letter."))
            if !own.isEmpty { lines.append(own) }
            if let paid = f.paid {
                let when = f.paidOn.map { say(" am \(day($0))", " le \(day($0))", " on \(day($0))") } ?? ""
                lines.append(say("Die Reparatur habe ich\(when) mit \(chf(paid)) selbst bezahlt, obwohl die Garantie noch lief. Ich bitte Sie, mir diesen Betrag zu erstatten.",
                                 "J’ai payé moi-même la réparation\(when), soit \(chf(paid)), alors que la garantie courait encore. Je vous prie de me rembourser ce montant.",
                                 "I paid \(chf(paid)) for the repair myself\(when), although the warranty was still running. Please refund this amount."))
            } else {
                lines.append(say("Der Artikel steht noch unter Garantie. Ich bitte Sie, ihn kostenlos zu reparieren oder zu ersetzen.",
                                 "L’article est encore sous garantie. Je vous prie de le réparer ou de le remplacer gratuitement.",
                                 "The item is still under warranty. Please repair or replace it free of charge."))
            }
            lines.append(say("Eine Kopie des Kaufbelegs liegt bei. Bitte teilen Sie mir schriftlich mit, wie Sie vorgehen.",
                             "Une copie de la quittance est jointe. Merci de m’indiquer par écrit la suite que vous y donnez.",
                             "A copy of the receipt is enclosed. Please tell me in writing how you will proceed."))
        case .refund:
            let when = f.paidOn.map { say(" am \(day($0))", " le \(day($0))", " on \(day($0))") } ?? ""
            let sum = f.paid.map(chf) ?? ""
            lines.append(say("Mir wurde\(when) ein Betrag von \(sum) belastet, den ich bereits bezahlt hatte.",
                             "Un montant de \(sum) m’a été débité\(when), alors que je l’avais déjà payé.",
                             "I was charged \(sum)\(when), which I had already paid."))
            if !own.isEmpty { lines.append(own) }
            lines.append(say("Bitte prüfen Sie dies und erstatten Sie mir den zu viel bezahlten Betrag.",
                             "Je vous prie de vérifier et de me rembourser le montant payé en trop.",
                             "Please check this and refund the amount I paid too much."))
        case .taxExtension:
            let until = f.date.map { say(" bis zum \(day($0))", " jusqu’au \(day($0))", " until \(day($0))") } ?? ""
            lines.append(say("Ich bitte Sie, mir die Frist zur Einreichung der oben erwähnten Steuererklärung\(until) zu verlängern.",
                             "Je vous prie de prolonger\(until) le délai de dépôt de la déclaration d’impôt mentionnée ci-dessus.",
                             "Please extend the deadline for filing the tax return named above\(until)."))
            lines.append(own.isEmpty ? say("Mir fehlen noch Unterlagen, die ich für die Steuererklärung brauche.",
                                           "Il me manque encore des documents nécessaires à la déclaration.",
                                           "I am still missing documents I need for the return.") : own)
            lines.append(say("Besten Dank für eine kurze Bestätigung.", "Je vous remercie de me le confirmer brièvement.",
                             "Thank you for a short confirmation."))
        }
        return lines
    }

    func chase(_ f: LetterFacts, sent: Day) -> [String] {
        [say("Am \(day(sent)) habe ich Ihnen in dieser Sache geschrieben. Bis heute habe ich keine Antwort erhalten.",
             "Le \(day(sent)), je vous ai écrit à ce sujet. Je n’ai pas reçu de réponse à ce jour.",
             "I wrote to you about this on \(day(sent)). I have not received an answer so far."),
         say("Bitte antworten Sie mir innert 10 Tagen schriftlich. Eine Kopie meines Schreibens liegt bei.",
             "Je vous prie de me répondre par écrit dans les 10 jours. Une copie de ma lettre est jointe.",
             "Please answer in writing within 10 days. A copy of my letter is enclosed.")]
    }
}
