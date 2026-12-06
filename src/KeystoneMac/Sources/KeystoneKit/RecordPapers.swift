import Foundation

/// Rules for a filed contract, ID or receipt (S-065): which kind of contract or date the AI's words mean.
public enum RecordPapers {
    /// The model's contract words (mobile, internet, tv_and_streaming, gym, leasing, rent, subscription, energy).
    public static func contractKind(_ subkind: String) -> ContractKind? {
        switch subkind.lowercased() {
        case "mobile": .mobile
        case "internet": .internet
        case "tv", "tv_and_streaming": .tv
        case "streaming": .streaming
        case "gym": .gym
        case "leasing": .leasing
        case "rent": .rent
        case "subscription", "membership": .membership
        case "energy", "electricity", "gas": .electricity
        case "other": .other
        default: nil
        }
    }

    /// The model's date words (passport, identity_card, driving_licence, car_inspection, vignette).
    public static func dateKind(_ subkind: String) -> ImportantDateKind? {
        switch subkind.lowercased() {
        case "passport": .passport
        case "identity_card", "id_card", "id": .idCard
        case "driving_licence", "driving_license": .drivingLicence
        case "car_inspection", "mfk": .mfk
        case "vignette": .vignette
        case "other": .other
        default: nil
        }
    }
}
