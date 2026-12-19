import Foundation

/// Where a medical bill stands with the health insurer (S-080).
public enum ClaimStage: Equatable, Sendable {
    case toSend
    case waiting(since: Day)
    case done
    /// The insurer got it directly, or it isn't covered.
    case nothingToClaim
}

/// Medical bills to claim back from the health insurer (S-080).
public enum HealthClaims {
    /// Claims run out 5 years after the bill (ATSG art. 24).
    public static let yearsToClaim = 5
    /// Days until a bill not sent, and an answer that hasn't come, need attention.
    public static let sendDays = 30, answerDays = 45

    private static let words = ["zahnarzt", "zahnärzt", "arzt", "ärzt", "dentist", "dr. med", "praxis", "spital", "klinik", "hospital", "clinic",
                                "hopital", "clinique", "medecin", "doctor", "apotheke", "pharmac", "physio", "optik", "optic", "opticien",
                                "psychotherap", "hebamme", "spitex", "radiolog", "rettungsdienst", "ambulan"]
    private static let others = ["tierarzt", "tierärzt", "tierklinik", "tierspital", "veterin", "kleintier"]

    /// A bill from a doctor, hospital, pharmacy or the like. Not the insurer's own bills: those are cost sharing or premiums.
    public static func isMedicalBill(title: String, sender: String, category: String, healthInsurers: [String]) -> Bool {
        let text = "\(title) \(sender)"
        func has(_ word: String) -> Bool { text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        if others.contains(where: has) { return false }
        if HealthCosts.isCostSharing(title: title, sender: sender, healthInsurers: healthInsurers) { return false }
        if healthInsurers.contains(where: { DuplicateFinder.sameSender($0, sender) }) { return false }
        return category == "Medical costs" || words.contains(where: has)
    }

    /// Dentists and opticians: basic insurance hardly ever pays them, so they don't count towards the deductible (S-085).
    public static func isDentalOrOptical(title: String, sender: String) -> Bool {
        let text = "\(title) \(sender)"
        return ["zahnarzt", "zahnärzt", "dental", "dentist", "optik", "optic"]
            .contains { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    public static func stage(sentOn: Day?, doneOn: Day?, nothingToClaim: Bool) -> ClaimStage {
        if nothingToClaim { return .nothingToClaim }
        if doneOn != nil { return .done }
        return sentOn.map { .waiting(since: $0) } ?? .toSend
    }

    public static func lastDay(billDate: Day) -> Day { billDate.adding(months: yearsToClaim * 12) }

    public static func needsAttention(_ stage: ClaimStage, billDate: Day, today: Day) -> Bool {
        switch stage {
        case .toSend: today.dayNumber - billDate.dayNumber >= sendDays && today <= lastDay(billDate: billDate)
        case .waiting(let since): today.dayNumber - since.dayNumber >= answerDays
        case .done, .nothingToClaim: false
        }
    }
}
