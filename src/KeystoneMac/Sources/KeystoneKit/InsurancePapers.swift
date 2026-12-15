import Foundation

/// Rules for saving a policy from a filed paper (S-061): which policy it is, which insurance kind, and from when its
/// premium counts in the expenses.
public enum InsurancePapers {
    /// When a premium starts counting: a new term that hasn't begun starts on its first day; otherwise the next payment
    /// after today in the current term, or the first of next month without a term end. Earlier payments are already in
    /// the bank balance.
    public static func premiumStart(_ recurrence: Recurrence, termEnd: Day?, today: Day) -> Day {
        guard let end = termEnd else { return today.monthStart.adding(months: 1) }
        let termStart = end.adding(months: -12).adding(days: 1)
        if termStart > today { return termStart }
        let months = recurrence.isRecurring ? recurrence.intervalMonths : 12
        var step = 1
        while termStart.adding(months: step * months) <= today { step += 1 }
        return termStart.adding(months: step * months)
    }

    /// The model's "health_basic" as `InsuranceKind.healthBasic`; nil for a word Keystone doesn't know.
    public static func kind(_ subkind: String) -> InsuranceKind? {
        let parts = subkind.lowercased().split { $0 == "_" || $0 == " " || $0 == "-" }
        guard let first = parts.first else { return nil }
        let name = String(first) + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
        return InsuranceKind(rawValue: name)
    }

    static let genericWords: Set<String> = ["versicherung", "versicherungen", "insurance", "assurance", "assurances",
        "assicurazioni", "krankenkasse", "krankenversicherung", "ag", "sa", "gmbh", "die", "la", "le", "group", "gruppe",
        "schweiz", "suisse", "svizzera", "switzerland"]

    /// Places in company names. "Velo Basel" and "Fitnesspark Basel" share a town, not an owner.
    static let places: Set<String> = ["basel", "stadt", "landschaft", "zurich", "bern", "luzern", "winterthur", "gallen", "genf", "geneve",
        "lausanne", "lugano", "biel", "bienne", "thun", "fribourg", "freiburg", "chur", "aarau", "solothurn", "olten", "zug", "schaffhausen",
        "sion", "sitten", "neuchatel", "neuenburg", "kanton", "canton"]

    /// Whether a text names the insurer by one of its own words: "Helsana" of "Helsana Versicherungen AG".
    public static func names(_ text: String, insurer: String) -> Bool {
        let words = Set(People.tokens(text))
        let own = People.tokens(insurer).filter { $0.count >= 3 && !genericWords.contains($0) }
        // A town counts only when the name has nothing else, as in "Zürich Versicherung".
        let telling = own.filter { !places.contains($0) }
        return (telling.isEmpty ? own : telling).contains(where: words.contains)
    }

    /// Policy and customer numbers compare without spaces, dots and dashes.
    public static func sameNumber(_ a: String, _ b: String) -> Bool {
        let clean = { (text: String) in text.filter { $0.isLetter || $0.isNumber }.lowercased() }
        return !clean(a).isEmpty && clean(a) == clean(b)
    }
}
