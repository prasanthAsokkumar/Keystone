import Foundation

/// One time money went out, as the finder sees it (S-067).
public struct Charge: Sendable, Equatable {
    /// The entry it comes from, as the app's own index.
    public var entry: Int
    public var text: String
    public var category: String
    public var amount: Decimal
    public var date: Day
    public var member: Int?
    /// Planned by a recurring entry, so the household knows about it.
    public var isPlanned: Bool
    /// The bank's reference when it came from a statement; two references are two real bookings.
    public var bankReference: String

    public init(entry: Int, text: String, category: String = "", amount: Decimal, date: Day, member: Int? = nil,
                isPlanned: Bool = false, bankReference: String = "") {
        self.entry = entry
        self.text = text
        self.category = category
        self.amount = amount
        self.date = date
        self.member = member
        self.isPlanned = isPlanned
        self.bankReference = bankReference
    }
}

public struct CoverFacts: Sendable, Equatable {
    public var kind: InsuranceKind
    public var member: Int?
    public var yearlyPremium: Decimal

    public init(kind: InsuranceKind, member: Int?, yearlyPremium: Decimal) {
        self.kind = kind
        self.member = member
        self.yearlyPremium = yearlyPremium
    }
}

/// Finds money worth checking in the household's figures. Careful on purpose: a wrong finding costs trust, so each rule
/// leaves out what varies by nature. All pure, tested one by one.
public enum MoneyFinder {
    // MARK: Who was paid

    private static let noise: Set<String> = ["ag", "gmbh", "sa", "sàrl", "sarl", "ltd", "twint", "kauf", "debit", "card", "karte",
                                             "zahlung", "lastschrift", "ebill", "online", "payment", "schweiz", "suisse", "switzerland"]

    /// Who a booking's text is about, without numbers, dates and company forms: "NETFLIX.COM 8841" and "Netflix com".
    public static func payee(_ text: String) -> String {
        let words = text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 1 && !noise.contains($0) }
        return words.prefix(3).joined(separator: " ")
    }

    // MARK: Regular charges

    public enum Rhythm: Equatable, Sendable {
        case monthly, yearly
        public var timesAYear: Decimal { self == .monthly ? 12 : 1 }
    }

    /// Nil when the dates don't come at an even pace.
    static func rhythm(_ dates: [Day]) -> Rhythm? {
        let gaps = zip(dates.dropFirst(), dates).map { $0.dayNumber - $1.dayNumber }
        if gaps.count >= 2, gaps.allSatisfy({ (25...36).contains($0) }) { return .monthly }
        if gaps.count >= 1, gaps.allSatisfy({ (350...380).contains($0) }) { return .yearly }
        return nil
    }

    private static func groups(_ charges: [Charge]) -> [[Charge]] {
        var order: [String] = [], found: [String: [Charge]] = [:]
        for charge in charges.sorted(by: { ($0.date, $0.entry) < ($1.date, $1.entry) }) {
            let name = payee(charge.text)
            guard !name.isEmpty else { continue }
            let key = "\(name)|\(charge.member.map(String.init) ?? "")"
            if found[key] == nil { order.append(key) }
            found[key, default: []].append(charge)
        }
        return order.map { found[$0]! }
    }

    // MARK: Price rises

    public struct PriceRise: Equatable, Sendable {
        public let latest: Charge
        public let before: Decimal
        public let since: Day
        public let rhythm: Rhythm
        public var yearly: Decimal { (latest.amount - before) * rhythm.timesAYear }
    }

    /// Own choices, not prices someone raised.
    private static let chosen: Set<String> = ["Taxes", "Pillar 3a", "Pension fund buy-in", "Donations", "Groceries"]

    /// A regular charge whose price went up and stayed up in the last two years. Bills that vary (power, phone by use) have
    /// many amounts or go down too, so they are left out.
    public static func priceRises(_ charges: [Charge], today: Day) -> [PriceRise] {
        let from = today.adding(months: -24)
        return groups(charges.filter { $0.date >= from && $0.date <= today && $0.amount > 0 && !chosen.contains($0.category) })
            .compactMap { group -> PriceRise? in
                guard let rhythm = rhythm(group.map(\.date)), let first = group.first, let last = group.last else { return nil }
                // Still running: the last one isn't older than its rhythm.
                guard today.dayNumber - last.date.dayNumber <= (rhythm == .monthly ? 45 : 400) else { return nil }
                let amounts = group.map(\.amount)
                guard zip(amounts.dropFirst(), amounts).allSatisfy({ $0 >= $1 }), Set(amounts).count <= 3 else { return nil }
                // Monthly: the new price must have come twice, or it may be a one-off.
                if rhythm == .monthly, amounts.filter({ $0 == last.amount }).count < 2 { return nil }
                guard last.amount > first.amount, last.amount <= first.amount * 2 else { return nil }
                let rise = PriceRise(latest: last, before: first.amount,
                                     since: group.first { $0.amount == last.amount }!.date, rhythm: rhythm)
                return last.amount >= first.amount * Decimal(string: "1.02")! && rise.yearly >= 6 ? rise : nil
            }
    }

    // MARK: Regular charges nobody planned

    public struct Regular: Equatable, Sendable {
        public let latest: Charge
        public let times: Int
        public var yearly: Decimal { latest.amount * 12 }
    }

    /// Charged every month at about the same price, yet neither a recurring entry nor a contract: perhaps a forgotten
    /// subscription. `known` are providers, insurers and recurring entries the household has.
    public static func unplannedRegular(_ charges: [Charge], known: [String], today: Day) -> [Regular] {
        let names = known.map(payee).filter { !$0.isEmpty }
        let everyday: Set<String> = chosen.union(["Rent", "Childcare"])
        return groups(charges.filter { !$0.isPlanned && $0.amount > 0 && $0.date <= today && $0.date >= today.adding(months: -12)
            && !everyday.contains($0.category) })
            .compactMap { group in
                guard group.count >= 3, let last = group.last, rhythm(group.map(\.date)) == .monthly,
                      today.dayNumber - last.date.dayNumber <= 40 else { return nil }
                let amounts = group.map(\.amount)
                guard amounts.max()! <= amounts.min()! * Decimal(string: "1.1")! else { return nil }
                let name = payee(last.text)
                let first = name.split(separator: " ").first.map(String.init) ?? name
                guard !names.contains(where: { $0.split(separator: " ").contains { $0 == first } }) else { return nil }
                return Regular(latest: last, times: group.count)
            }
    }

    // MARK: Charged twice

    /// The same amount to the same payee within three days, as two bookings the bank numbered differently.
    /// Small amounts (two coffees) are left out.
    public static func chargedTwice(_ charges: [Charge], today: Day) -> [(first: Charge, second: Charge)] {
        let from = today.adding(months: -12)
        let booked = charges.filter { !$0.isPlanned && !$0.bankReference.isEmpty && $0.amount >= 20 && $0.date >= from && $0.date <= today }
        var pairs: [(Charge, Charge)] = []
        for group in groups(booked) {
            var used = Set<Int>()
            for (i, a) in group.enumerated() where !used.contains(i) {
                for (j, b) in group.enumerated().dropFirst(i + 1) where !used.contains(j) {
                    if a.amount == b.amount, b.date.dayNumber - a.date.dayNumber <= 3, a.bankReference != b.bankReference {
                        pairs.append((a, b))
                        used.formUnion([i, j])
                        break
                    }
                }
            }
        }
        return pairs.map { (first: $0.0, second: $0.1) }
    }

    // MARK: Double cover

    /// What one policy covers; a combined household policy covers two things.
    private static func covers(_ kind: InsuranceKind) -> Set<InsuranceKind> {
        switch kind {
        case .householdLiability: [.householdContents, .privateLiability]
        // Several of these can each be right: two cars, two pets, two homes, two life insurances.
        case .car, .building, .life, .pet, .healthSupplementary, .accident, .incomeProtection, .other: []
        default: [kind]
        }
    }

    /// Pairs where one policy's cover is inside the other's. `extra` is the one that looks superfluous.
    public static func doubleCover(_ policies: [CoverFacts]) -> [(extra: Int, other: Int)] {
        var pairs: [(extra: Int, other: Int)] = []
        var extras = Set<Int>()
        for (i, a) in policies.enumerated() {
            for (j, b) in policies.enumerated().dropFirst(i + 1) {
                let ca = covers(a.kind), cb = covers(b.kind)
                guard !ca.isEmpty, !cb.isEmpty, ca.isSubset(of: cb) || cb.isSubset(of: ca) else { continue }
                // A shared policy covers everyone; two members' own policies don't cover each other.
                guard a.member == nil || b.member == nil || a.member == b.member else { continue }
                if a.kind == .healthBasic, a.member == nil || b.member == nil { continue }
                // The narrower one is the extra; with the same cover, the dearer one.
                let aIsExtra = ca == cb ? a.yearlyPremium >= b.yearlyPremium : ca.isSubset(of: cb)
                let pair = aIsExtra ? (extra: i, other: j) : (extra: j, other: i)
                if extras.insert(pair.extra).inserted { pairs.append(pair) }
            }
        }
        return pairs
    }

    // MARK: Deductions filed under the wrong category

    /// The deductible category a booking's words point to, when it has another one now. Only full matches of words, and only
    /// categories that count from the first francs (medical costs count above 5% of income, so they promise nothing).
    public static func missedDeduction(text: String, category: String) -> String? {
        guard ["", "Other", "Bills"].contains(category) else { return nil }
        let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        let donations: Set<String> = ["spende", "spenden", "donation", "unicef", "caritas", "helvetas", "rega", "wwf", "greenpeace",
                                      "msf", "heks", "pro", "krebsliga", "rotkreuz", "dons"]
        let childcare: Set<String> = ["kita", "kindertagesstätte", "kinderkrippe", "krippe", "tagesmutter", "tagesfamilie", "crèche",
                                      "garderie", "daycare", "nursery", "hort"]
        if !words.isDisjoint(with: childcare) { return "Childcare" }
        // "pro" alone says nothing; Pro Juventute and friends do.
        let named = words.contains("pro") && !words.isDisjoint(with: ["juventute", "senectute", "infirmis", "natura"])
        return named || !words.subtracting(["pro"]).isDisjoint(with: donations) ? "Donations" : nil
    }

    /// Donations count from CHF 100 a year.
    public static let donationMinimum: Decimal = 100

    // MARK: Repairs a warranty covered

    /// A repair paid while the item was covered: the text names the item and a repair.
    public static func isRepair(text: String, date: Day, of item: String, purchased: Day, months: Int) -> Bool {
        guard date > purchased, WarrantyTerm.isCovered(purchased: purchased, months: months, today: date) else { return false }
        let repair = ["repair", "reparatur", "réparation", "reparation", "service", "ersatzteil", "spare part"]
        guard repair.contains(where: { text.localizedCaseInsensitiveContains($0) }) else { return false }
        // The whole name, so "Bike" isn't found in "Motorbike".
        return text.range(of: #"(?<!\p{L})"# + NSRegularExpression.escapedPattern(for: item) + #"(?!\p{L})"#,
                          options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Paid after the end

    /// A recurring cost that goes on after its contract ended.
    public static func paidAfterEnd(termEnd: Day?, renews: Bool, costEnd: Day?, recurrence: Recurrence, today: Day) -> Bool {
        guard let termEnd, !renews, termEnd < today, recurrence.isRecurring else { return false }
        return costEnd.map { $0 > termEnd } ?? true
    }
}
