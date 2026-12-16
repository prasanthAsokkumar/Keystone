// Read on the Mac only, like `BankStatement`.
#if os(macOS)
import Foundation

/// An earlier entry, as category guessing and duplicate checks see it.
public struct EarlierEntry: Sendable {
    public var text: String
    public var category: String
    public var isIncome: Bool
    public var date: Day
    public var bankReference: String?

    public init(text: String, category: String, isIncome: Bool, date: Day, bankReference: String? = nil) {
        self.text = text
        self.category = category
        self.isIncome = isIncome
        self.date = date
        self.bankReference = bankReference
    }
}

/// One booking of a statement, ready to tick (S-048).
public struct StatementRow: Equatable, Sendable, Identifiable {
    public var id: String { line.reference }
    public var line: BankLine
    public var category: String
    /// Money moved to or from another of the household's own accounts.
    public var isTransfer: Bool
    /// Already imported (same bank reference); shown but not ticked and never added again.
    public var isDuplicate: Bool
    public var isTicked: Bool
}

/// Turns a statement into rows to tick: duplicates left out, categories guessed, own accounts recognised.
public enum StatementImport {
    public static func rows(_ statement: BankStatement, earlier: [EarlierEntry], ownIbans: Set<String>) -> [StatementRow] {
        var known = Set(earlier.compactMap(\.bankReference))
        let own = Set(ownIbans.compactMap(BankStatements.normalize))
        return statement.lines.map { line in
            // A reference already seen, here or earlier in this file, is never imported twice.
            let duplicate = !known.insert(line.reference).inserted
            let transfer = line.counterIban.map(own.contains) ?? false
            let category = transfer ? "" : CategoryGuesser.guess(line.text, isIncome: line.amount > 0, earlier: earlier)
            return StatementRow(line: line, category: category, isTransfer: transfer, isDuplicate: duplicate, isTicked: !duplicate)
        }
    }
}

/// Suggests a category for a booking: first from how the household filed the same payee before, then from
/// well-known Swiss shops, insurers, utilities and offices.
public enum CategoryGuesser {
    static let known: [(category: String, income: Bool, words: [String])] = [
        ("Salary", true, ["lohn", "salaer", "salar", "salary", "gehalt", "lohnzahlung", "salaire"]),
        ("Groceries", false, ["migros", "coop", "denner", "lidl", "aldi", "volg", "spar ", "landi", "alnatura", "farmy"]),
        ("Transport", false, ["sbb", "cff", "bls", "postauto", "vbz", "bvb", "tpg", "mobility", "uber", "tankstelle", "shell",
                              "avia", "socar", "parking", "parkhaus", "easypark"]),
        ("Subscriptions", false, ["swisscom", "sunrise", "salt ", "netflix", "spotify", "apple.com", "youtube", "disney",
                                  "wingo", "yallo", "upc", "digitec", "microsoft"]),
        ("Health insurance", false, ["helsana", "css ", "swica", "sanitas", "visana", "concordia", "assura", "groupe mutuel",
                                     "atupri", "kpt", "sympany", "egk", "oekk", "kolping", "krankenkasse"]),
        ("Other insurance", false, ["mobiliar", "axa", "zurich vers", "allianz", "generali", "baloise", "helvetia", "vaudoise",
                                    "smile.direct", "tcs", "versicherung"]),
        ("Taxes", false, ["steuerverwaltung", "steueramt", "steuer", "administration fiscale", "impots"]),
        ("Rent", false, ["miete", "mietzins", "loyer"]),
        ("Bills", false, ["iwb", "ewz", "ekz", "bkw", "groupe e", "romande energie", "primeo", "energie", "strom", "serafe",
                          "wasser", "gasversorgung"]),
        ("Pillar 3a", false, ["3a", "viac", "frankly", "finpension", "vorsorgekonto"]),
        ("Childcare", false, ["kita", "krippe", "tagesstaette", "hort ", "creche"]),
        ("Medical costs", false, ["apotheke", "pharmacie", "zahnarzt", "spital", "hopital", "dr. med", "arztpraxis"]),
        ("Donations", false, ["spende", "unicef", "caritas", "rotes kreuz", "srk", "msf", "wwf", "glueckskette", "heks"]),
    ]

    public static func guess(_ text: String, isIncome: Bool, earlier: [EarlierEntry]) -> String {
        let key = payeeKey(text)
        if !key.isEmpty, let match = earlier
            .filter({ $0.isIncome == isIncome && !$0.category.isEmpty && payeeKey($0.text) == key })
            .max(by: { $0.date < $1.date }) {
            return match.category
        }
        let plain = " \(self.plain(text)) "
        return known.first { $0.income == isIncome && $0.words.contains { plain.contains($0) } }?.category ?? "Other"
    }

    /// The payee's first two words, lower case without accents: "Migros Basel 1234" and "MIGROS BASEL" match.
    static func payeeKey(_ text: String) -> String {
        plain(text).split(separator: " ").filter { $0.contains(where: \.isLetter) }.prefix(2).joined(separator: " ")
    }

    static func plain(_ text: String) -> String {
        let lowered = text.lowercased().replacingOccurrences(of: "ä", with: "ae").replacingOccurrences(of: "ö", with: "oe")
            .replacingOccurrences(of: "ü", with: "ue").folding(options: .diacriticInsensitive, locale: nil)
        return String(lowered.map { $0.isLetter || $0.isNumber || $0 == "." ? $0 : " " })
    }
}
#endif
