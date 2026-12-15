import Foundation

/// What insurances and contracts are called in a letter's language, whatever language the app speaks.
extension Letters {
    public static func name(of kind: InsuranceKind, in language: LetterLanguage) -> String {
        let names: (String, String, String) = switch kind {
        case .healthBasic: ("Grundversicherung", "Assurance de base", "Basic health insurance")
        case .healthSupplementary: ("Zusatzversicherung", "Assurance complémentaire", "Supplementary health insurance")
        case .accident: ("Unfallversicherung", "Assurance-accidents", "Accident insurance")
        case .householdLiability: ("Hausrat- und Privathaftpflichtversicherung", "Assurance ménage et responsabilité civile", "Contents and liability insurance")
        case .householdContents: ("Hausratversicherung", "Assurance ménage", "Household contents insurance")
        case .privateLiability: ("Privathaftpflichtversicherung", "Assurance responsabilité civile privée", "Personal liability insurance")
        case .building: ("Gebäudeversicherung", "Assurance bâtiment", "Building insurance")
        case .car: ("Motorfahrzeugversicherung", "Assurance véhicule", "Car insurance")
        case .legalProtection: ("Rechtsschutzversicherung", "Assurance de protection juridique", "Legal protection insurance")
        case .life: ("Lebensversicherung", "Assurance-vie", "Life insurance")
        case .incomeProtection: ("Erwerbsausfallversicherung", "Assurance perte de gain", "Income protection insurance")
        case .travel: ("Reiseversicherung", "Assurance voyage", "Travel insurance")
        case .pet: ("Tierversicherung", "Assurance pour animaux", "Pet insurance")
        case .other: ("Versicherung", "Assurance", "Insurance")
        }
        return pick(names, language)
    }

    public static func name(of kind: ContractKind, in language: LetterLanguage) -> String {
        let names: (String, String, String) = switch kind {
        case .mobile: ("Mobilfunkvertrag", "Abonnement mobile", "Mobile contract")
        case .internet: ("Internetvertrag", "Abonnement internet", "Internet contract")
        case .tv: ("TV-Vertrag", "Abonnement TV", "TV contract")
        case .electricity: ("Stromvertrag", "Contrat d’électricité", "Electricity contract")
        case .rent: ("Mietvertrag", "Contrat de bail", "Rental contract")
        case .leasing: ("Leasingvertrag", "Contrat de leasing", "Leasing contract")
        case .gym: ("Fitnessabonnement", "Abonnement de fitness", "Gym membership")
        case .streaming: ("Abonnement", "Abonnement", "Subscription")
        case .membership: ("Mitgliedschaft", "Affiliation", "Membership")
        case .other: ("Vertrag", "Contrat", "Contract")
        }
        return pick(names, language)
    }

    /// The town a letter is dated from: the address's last line without its postcode, "4051 Basel" → "Basel".
    public static func place(address: String) -> String {
        let lines = address.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let last = lines.last else { return "" }
        return last.split(separator: " ").drop { $0.contains(where: \.isNumber) }.joined(separator: " ")
    }

    private static func pick(_ names: (String, String, String), _ language: LetterLanguage) -> String {
        switch language {
        case .german: names.0
        case .french: names.1
        case .english: names.2
        }
    }
}
