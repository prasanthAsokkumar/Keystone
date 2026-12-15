import Foundation

/// What the model suggests for a paper being filed (S-060); every field may be missing.
public struct PaperDetails: Equatable, Sendable, Codable {
    public var kind: DocumentKind?
    public var title: String
    public var sender: String
    public var date: Day?
    public var amount: Decimal?
    public var dueDate: Day?
    /// Who it is for, as written on it; `People.match` finds the member.
    public var person: String
    /// What else the paper should be kept as: a policy under Insurance (S-061), a contract or date (S-065).
    public var record: PaperRecord?

    public init(kind: DocumentKind? = nil, title: String = "", sender: String = "", date: Day? = nil, amount: Decimal? = nil,
                dueDate: Day? = nil, person: String = "", record: PaperRecord? = nil) {
        self.record = record
        self.kind = kind
        self.title = title
        self.sender = sender
        self.date = date
        self.amount = amount
        self.dueDate = dueDate
        self.person = person
    }
}

/// The insurance policy, contract, important date or purchase a paper describes; every detail may be missing.
public struct PaperRecord: Equatable, Sendable, Codable {
    public enum Kind: String, Sendable, Codable { case insurance, contract, date, warranty }
    public var kind: Kind
    /// The model's word for the type, like "health_basic" or "mobile"; empty when it didn't say.
    public var subkind: String
    /// The policy, customer or contract number.
    public var reference: String
    /// The premium or price for one `frequency`.
    public var cost: Decimal?
    public var frequency: Recurrence?
    /// When the current term ends, or a date's expiry.
    public var endDate: Day?
    public var noticeMonths: Int?
    public var item: String

    public init(kind: Kind, subkind: String = "", reference: String = "", cost: Decimal? = nil, frequency: Recurrence? = nil,
                endDate: Day? = nil, noticeMonths: Int? = nil, item: String = "") {
        self.kind = kind
        self.subkind = subkind
        self.reference = reference
        self.cost = cost
        self.frequency = frequency
        self.endDate = endDate
        self.noticeMonths = noticeMonths
        self.item = item
    }
}

/// Money a paper says comes in or goes out, suggested as an entry.
public struct SuggestedEntry: Equatable, Sendable {
    public var description: String
    public var amount: Decimal
    public var isIncome: Bool
    public var date: Day
    public var recurrence: Recurrence
    public var category: String

    public init(description: String, amount: Decimal, isIncome: Bool, date: Day, recurrence: Recurrence, category: String) {
        self.description = description
        self.amount = amount
        self.isIncome = isIncome
        self.date = date
        self.recurrence = recurrence
        self.category = category
    }
}

/// The figures of a pension letter; every one may be missing.
public struct PensionLetter: Equatable, Sendable {
    public var pillar: PensionPillar?
    public var provider: String
    public var date: Day?
    public var balance, paidIn, projectedCapital, projectedPension, buyIn: Decimal?
    public var person: String

    public init(pillar: PensionPillar?, provider: String, date: Day?, balance: Decimal?, paidIn: Decimal?,
                projectedCapital: Decimal?, projectedPension: Decimal?, buyIn: Decimal?, person: String) {
        self.pillar = pillar
        self.provider = provider
        self.date = date
        self.balance = balance
        self.paidIn = paidIn
        self.projectedCapital = projectedCapital
        self.projectedPension = projectedPension
        self.buyIn = buyIn
        self.person = person
    }
}

/// The questions Keystone asks the local model about a paper, and how it reads the answers (S-060).
public enum PaperAI {
    public static func describe(_ document: AIDocument, with model: some AIModel, today: Day, household: [String]) async throws -> PaperDetails {
        let answer = try await model.answer(instructions: detailsInstructions(today: today) + personInstructions(household),
                                            document: document, request: "Describe this document.",
                                            schema: withPerson(detailsSchema))
        return try parseDetails(answer)
    }

    public static func entries(_ document: AIDocument, with model: some AIModel, today: Day) async throws -> [SuggestedEntry] {
        let answer = try await model.answer(instructions: entryInstructions(today: today), document: document,
                                            request: "List its entries.", schema: entrySchema)
        return try parseEntries(answer, today: today)
    }

    public static func pension(_ document: AIDocument, with model: some AIModel, household: [String]) async throws -> PensionLetter {
        let answer = try await model.answer(instructions: pensionInstructions + personInstructions(household), document: document,
                                            request: "Read the figures from this pension statement.", schema: withPerson(pensionSchema))
        return try parsePension(answer)
    }

    // MARK: Describing a paper

    static func detailsInstructions(today: Day) -> String {
        """
        You file household paperwork. Describe the document so it can be filed and found again.
        Documents may be in English, German, French or Italian. Today is \(today.iso).

        - type: bill (something to pay, incl. premium invoices), invoice (from a shop or service), letter, notice
          (official notices, e.g. tax, authorities, rent changes), contract, policy (the insurance policy itself: "Police",
          "Versicherungspolice", "police d'assurance"), statement (bank, card or pension account statements, incl. a
          pension fund certificate "Vorsorgeausweis" and 3a statements), payslip, other.
        - title: short and specific, 2 to 6 words, in English, e.g. "Health insurance premium 2027", "Tax assessment 2025".
        - sender: the company, office or person who sent it, e.g. "Helsana", "Steuerverwaltung Basel-Stadt".
        - date: the date printed on the document (YYYY-MM-DD).
        - amount: for bills and invoices, the total to pay ("Total", "Gesamtbetrag", "zu bezahlen", "Montant") as a
          plain number without thousands separators, e.g. 1'272.35 becomes 1272.35. Otherwise 0.
        - due_date: when a bill or invoice must be paid (YYYY-MM-DD), otherwise empty.

        Whether the household should also keep track of this paper elsewhere:
        - record: "insurance" for an insurance policy or a yearly policy or premium overview ("Police",
          "Versicherungsausweis", "Prämienübersicht"); not for a single premium bill. "contract" for a contract or
          contract confirmation for a service paid regularly (mobile, internet, TV, streaming, gym, leasing, rent,
          electricity or gas). "date" for an identity document, passport, driving licence, or a car inspection notice
          ("MFK", "Aufgebot zur Fahrzeugprüfung"). "warranty" for a purchase receipt or invoice for a durable item
          (electronics, an appliance, furniture, a bike) worth at least 50. Otherwise "none".
        - record_kind: for insurance one of health_basic (KVG/LAMal basic health insurance), health_supplementary (VVG),
          accident, household_liability (household contents and private liability together), household_contents
          (Hausrat only), private_liability (Privathaftpflicht only), building, car (car or motorbike), legal_protection,
          life, income_protection (Erwerbsunfähigkeit), travel, pet, other; for a contract one of mobile,
          internet, tv_and_streaming, gym, leasing, rent, subscription, energy, other; for a date one of passport,
          identity_card, driving_licence, car_inspection, vignette, other. Otherwise empty.
        - reference: the policy, customer or contract number, otherwise empty.
        - cost: the premium or price for one period (monthly, quarterly or yearly) as a plain number; for a warranty
          the item's price. Otherwise 0.
        - frequency: how often the cost is paid: monthly, quarterly, yearly, or once.
        - end_date: when the current term ends ("Vertragsende", "Ablauf", "gültig bis", "Laufzeit bis"), or for a date
          the expiry or appointment date (YYYY-MM-DD). Otherwise empty.
        - notice_months: the notice period in months ("Kündigungsfrist 3 Monate"), otherwise 0.
        - item: for a warranty, the product bought, e.g. "Dishwasher Bosch Serie 4". Otherwise empty.
        """
    }

    static let detailsSchema: [String: JSONValue] = [
        "type": "object",
        "properties": .object([
            "type": .object(["type": "string", "enum": .array(DocumentKind.allCases.map { .string($0.rawValue) })]),
            "title": .object(["type": "string"]),
            "sender": .object(["type": "string"]),
            "date": .object(["type": "string"]),
            "amount": .object(["type": "number"]),
            "due_date": .object(["type": "string"]),
            "record": .object(["type": "string", "enum": .array(["none", "insurance", "contract", "date", "warranty"])]),
            "record_kind": .object(["type": "string"]),
            "reference": .object(["type": "string"]),
            "cost": .object(["type": "number"]),
            "frequency": .object(["type": "string", "enum": .array(["monthly", "quarterly", "yearly", "once"])]),
            "end_date": .object(["type": "string"]),
            "notice_months": .object(["type": "number"]),
            "item": .object(["type": "string"]),
        ]),
        "required": .array(["type", "title", "sender", "date", "amount", "due_date", "record", "record_kind", "reference",
                            "cost", "frequency", "end_date", "notice_months", "item"]),
    ]

    public static func parseDetails(_ json: String) throws -> PaperDetails {
        let answer = try object(json)
        return PaperDetails(kind: DocumentKind(rawValue: text(answer["type"]).lowercased()),
                            title: limited(text(answer["title"])), sender: limited(text(answer["sender"])),
                            date: day(answer["date"]), amount: positive(answer["amount"]), dueDate: day(answer["due_date"]),
                            person: text(answer["person"]), record: record(answer))
    }

    /// The record part of an answer; nil for "none" or an answer without one.
    static func record(_ answer: [String: JSONValue]) -> PaperRecord? {
        guard let kind = PaperRecord.Kind(rawValue: text(answer["record"]).lowercased()) else { return nil }
        let frequency: Recurrence? = switch text(answer["frequency"]).lowercased() {
        case "monthly": .monthly
        case "quarterly": .quarterly
        case "yearly": .yearly
        case "once": .oneTime
        default: nil
        }
        let notice = positive(answer["notice_months"]).map { NSDecimalNumber(decimal: $0).intValue }
        return PaperRecord(kind: kind, subkind: text(answer["record_kind"]).lowercased(), reference: String(text(answer["reference"]).prefix(100)),
                           cost: positive(answer["cost"]), frequency: frequency, endDate: day(answer["end_date"]),
                           noticeMonths: notice.flatMap { (1...24).contains($0) ? $0 : nil }, item: limited(text(answer["item"])))
    }

    // MARK: Entries in a paper

    static func entryInstructions(today: Day) -> String {
        """
        You read household finance documents for a budgeting app and list the money that comes in or goes out.
        Documents may be in English, German, French or Italian. Amounts are in CHF unless the document says otherwise.
        Today is \(today.iso).

        - Bill or invoice: one expense for the total amount due, dated on the due date (or the invoice date if there is none).
        - Payslip: one income for the net pay that is paid out.
        - Bank or card statement: one entry per transaction, with money in as income and money out as expense.
        - Insurance policy, contract or subscription: one entry for the regular premium, with its frequency.
        Frequency is "once" unless the document clearly says the amount repeats (monthly, every 3 months, yearly / jährlich / annuel).
        Date: when the money actually moves, i.e. the due date ("zahlbar bis", "fällig", "échéance", "due") or the booking
        date on a statement. Use the invoice date only if there is no other date.
        Amounts are always positive numbers; "type" says whether it is income or an expense.
        Description: short and clear, 2 to 5 words: the company and what it's for ("Swisscom mobile", "Helsana basic insurance").
        Category: one of \((Categories.expense + Categories.income.filter { !Categories.expense.contains($0) }).joined(separator: ", ")).
        Skip totals, balances, subtotals, VAT lines and anything that isn't a payment. If there are none, return an empty list.
        """
    }

    static let entrySchema: [String: JSONValue] = [
        "type": "object",
        "properties": .object(["entries": .object([
            "type": "array",
            "items": .object([
                "type": "object",
                "properties": .object([
                    "description": .object(["type": "string"]),
                    "amount": .object(["type": "number"]),
                    "type": .object(["type": "string", "enum": .array(["expense", "income"])]),
                    "date": .object(["type": "string"]),
                    "frequency": .object(["type": "string", "enum": .array(["once", "monthly", "quarterly", "yearly"])]),
                    "category": .object(["type": "string"]),
                ]),
                "required": .array(["description", "amount", "type", "date", "frequency", "category"]),
            ]),
        ])]),
        "required": .array(["entries"]),
    ]

    /// Reads the entries, skipping ones without an amount or a description.
    public static func parseEntries(_ json: String, today: Day) throws -> [SuggestedEntry] {
        guard case .array(let items)? = try object(json)["entries"] else { return [] }
        return items.compactMap { item -> SuggestedEntry? in
            guard case .object(let entry) = item, let amount = positive(entry["amount"]) else { return nil }
            let description = limited(text(entry["description"]))
            guard !description.isEmpty else { return nil }
            let recurrence: Recurrence = switch text(entry["frequency"]).lowercased() {
            case "monthly": .monthly
            case "quarterly": .quarterly
            case "yearly", "annual", "annually": .yearly
            default: .oneTime
            }
            let isIncome = text(entry["type"]).lowercased() == "income"
            let suggested = text(entry["category"])
            let known = (isIncome ? Categories.income : Categories.expense).first { $0.lowercased() == suggested.lowercased() }
            return SuggestedEntry(description: description, amount: amount, isIncome: isIncome, date: day(entry["date"]) ?? today,
                                  recurrence: recurrence, category: known ?? "Other")
        }
    }

    // MARK: Pension letters

    static let pillars: [String: PensionPillar] = [
        "ahv": .ahv, "pension_fund": .pensionFund, "vested_benefits": .vestedBenefits, "pillar_3a": .pillar3a, "pillar_3b": .pillar3b,
    ]

    static let pensionInstructions = """
        You read Swiss retirement provision statements for a household budgeting app.
        Letters may be in German, French, Italian or English. Amounts are in CHF.

        - pillar: pension_fund for a pension fund certificate ("Vorsorgeausweis", "Pensionskasse", "certificat de
          prévoyance", BVG/LPP); vested_benefits for a vested benefits account ("Freizügigkeitskonto/-police");
          pillar_3a for a 3a account or policy ("Säule 3a", "Vorsorgekonto 3a", "pilier 3a"); pillar_3b for other
          life insurance or savings; ahv for AHV/AVS letters ("Individuelles Konto", "Rentenvorausberechnung").
        - provider: the pension fund, bank or insurer, e.g. "Pensionskasse Basel-Stadt", "VIAC", "Swiss Life".
        - date: the date the figures are valid on ("per", "Stichtag", "au"), YYYY-MM-DD.
        - balance: the current retirement savings: "Altersguthaben", "vorhandenes Sparkapital", "avoir de vieillesse",
          or the account balance ("Kontostand", "Saldo"). For AHV letters 0.
        - paid_in: contributions paid in during the year, if shown. Otherwise 0.
        - projected_capital: projected retirement savings at age 65 ("voraussichtliches Altersguthaben mit 65"). Otherwise 0.
        - projected_pension: projected YEARLY old-age pension at 65 ("Altersrente", "rente de vieillesse"). If the letter
          only shows a monthly pension, multiply it by 12. Otherwise 0.
        - buy_in: the maximum voluntary buy-in still possible ("Einkaufspotenzial", "möglicher Einkauf"). Otherwise 0.
        All amounts are plain numbers without thousands separators, e.g. 123'456.70 becomes 123456.70.
        """

    static let pensionSchema: [String: JSONValue] = [
        "type": "object",
        "properties": .object([
            "pillar": .object(["type": "string", "enum": .array(pillars.keys.sorted().map { .string($0) })]),
            "provider": .object(["type": "string"]),
            "date": .object(["type": "string"]),
            "balance": .object(["type": "number"]),
            "paid_in": .object(["type": "number"]),
            "projected_capital": .object(["type": "number"]),
            "projected_pension": .object(["type": "number"]),
            "buy_in": .object(["type": "number"]),
        ]),
        "required": .array(["pillar", "provider", "date", "balance", "paid_in", "projected_capital", "projected_pension", "buy_in"]),
    ]

    public static func parsePension(_ json: String) throws -> PensionLetter {
        let answer = try object(json)
        return PensionLetter(pillar: pillars[text(answer["pillar"]).lowercased()], provider: limited(text(answer["provider"])),
                             date: day(answer["date"]), balance: positive(answer["balance"]), paidIn: positive(answer["paid_in"]),
                             projectedCapital: positive(answer["projected_capital"]),
                             projectedPension: positive(answer["projected_pension"]), buyIn: positive(answer["buy_in"]),
                             person: text(answer["person"]))
    }

    // MARK: Who it is for

    static func personInstructions(_ household: [String]) -> String {
        household.isEmpty ? "\n- person: always empty." : """

            - person: the one person the document is about, written as on the document: the insured person, patient,
              employee, taxpayer, account or policy holder, or student. If there is no such person, the addressee.
              The household members are: \(household.joined(separator: ", ")). Prefer their names as written there.
              Leave it empty if the document is for several of them together (e.g. "Familie …", a joint account),
              or if you can't tell.
            """
    }

    static func withPerson(_ schema: [String: JSONValue]) -> [String: JSONValue] {
        var schema = schema
        if case .object(var properties)? = schema["properties"] {
            properties["person"] = .object(["type": "string"])
            schema["properties"] = .object(properties)
        }
        if case .array(let required)? = schema["required"] { schema["required"] = .array(required + ["person"]) }
        return schema
    }

    // MARK: Reading answers

    static func object(_ json: String) throws -> [String: JSONValue] {
        guard case .object(let answer)? = try? JSONDecoder().decode(JSONValue.self, from: Data(json.utf8)) else {
            throw AIError.unreadableAnswer
        }
        return answer
    }

    static func text(_ value: JSONValue?) -> String {
        if case .string(let text)? = value { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        return ""
    }

    static func limited(_ text: String) -> String { String(text.prefix(200)) }

    /// Accepts numbers and texts like "1'234.50" or "CHF 1,234.50"; negative amounts count by their size.
    static func positive(_ value: JSONValue?) -> Decimal? {
        let number: Decimal? = switch value {
        case .number(let number)?: Decimal(string: String(number))
        case .string(let raw)?: Decimal(string: raw.replacingOccurrences(of: "CHF", with: "")
            .filter { !"'’, ".contains($0) }, locale: Locale(identifier: "en_US_POSIX"))
        default: nil
        }
        guard let number, number != 0 else { return nil }
        return abs(number).rounded(2)
    }

    /// "2027-01-31", or the Swiss "31.01.2027" some models answer with.
    static func day(_ value: JSONValue?) -> Day? {
        let raw = text(value)
        let iso = raw.split(separator: "-").compactMap { Int($0) }
        if iso.count == 3, iso[0] > 1900 { return Day(validYear: iso[0], month: iso[1], day: iso[2]) }
        let swiss = raw.split(separator: ".").compactMap { Int($0) }
        if swiss.count == 3, swiss[2] > 1900 { return Day(validYear: swiss[2], month: swiss[1], day: swiss[0]) }
        return nil
    }
}

/// Finds the member a paper is for from the name written on it (S-060).
public enum People {
    /// The index of the member, or nil when the name fits nobody or several (a shared family name alone means shared).
    public static func match(_ written: String, members: [String]) -> Int? {
        let words = Set(tokens(written))
        guard !words.isEmpty else { return nil }
        let names = members.map(tokens)
        // A word in only one member's name tells them apart; the family name everyone shares doesn't.
        let found = Set(names.indices.filter { index in
            names[index].contains { word in words.contains(word) && names.filter { $0.contains(word) }.count == 1 }
        })
        return found.count == 1 ? found.first : nil
    }

    static func tokens(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter }.map(String.init).filter { $0.count > 1 }
    }
}

extension Day {
    /// nil for a date that doesn't exist, like 31 February.
    init?(validYear year: Int, month: Int, day: Int) {
        guard (1...12).contains(month), (1...31).contains(day),
              let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day)),
              Calendar(identifier: .gregorian).component(.day, from: date) == day else { return nil }
        self.init(year, month, day)
    }
}
