import Foundation
import KeystoneKit

// The names and symbols of the kinds. The iPhone app builds this file too (src/KeystonePhone), so nothing here may need
// the rest of the Mac app.

extension InsuranceKind {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .healthBasic: "Health Insurance (Basic)"
        case .healthSupplementary: "Health Insurance (Supplementary)"
        case .accident: "Accident"
        case .householdLiability: "Household Contents and Liability"
        case .householdContents: "Household Contents"
        case .privateLiability: "Private Liability"
        case .building: "Building"
        case .car: "Car and Motorbike"
        case .legalProtection: "Legal Protection"
        case .life: "Life"
        case .incomeProtection: "Income Protection"
        case .travel: "Travel"
        case .pet: "Pet"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .healthBasic, .healthSupplementary: "cross.case"
        case .accident: "bandage"
        case .householdLiability, .householdContents: "sofa"
        case .privateLiability: "person.badge.shield.checkmark"
        case .building: "house"
        case .car: "car"
        case .legalProtection: "scale.3d"
        case .life: "heart"
        case .incomeProtection: "banknote"
        case .travel: "airplane"
        case .pet: "pawprint"
        case .other: "umbrella"
        }
    }
}

extension DocumentKind {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .bill: "Bill"
        case .invoice: "Invoice"
        case .letter: "Letter"
        case .notice: "Notice"
        case .contract: "Contract"
        case .policy: "Policy"
        case .statement: "Statement"
        case .payslip: "Payslip"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .bill, .invoice: "doc.text"
        case .letter, .notice: "envelope"
        case .contract: "signature"
        case .policy: "umbrella"
        case .statement: "list.bullet.rectangle"
        case .payslip: "banknote"
        case .other: "doc"
        }
    }
}

extension ImportantDateKind {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .passport: "Passport"
        case .idCard: "ID Card"
        case .drivingLicence: "Driving Licence"
        case .mfk: "Vehicle Inspection (MFK)"
        case .tyres: "Tyre Change"
        case .vignette: "Motorway Vignette"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .passport: "globe.europe.africa"
        case .idCard: "person.text.rectangle"
        case .drivingLicence: "car.side"
        case .mfk: "wrench.and.screwdriver"
        case .tyres: "snowflake"
        case .vignette: "road.lanes"
        case .other: "calendar"
        }
    }
}

extension ContractKind {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .mobile: "Mobile"
        case .internet: "Internet"
        case .tv: "TV"
        case .electricity: "Electricity"
        case .rent: "Rent"
        case .leasing: "Leasing"
        case .gym: "Gym"
        case .streaming: "Streaming"
        case .membership: "Membership"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .mobile: "iphone"
        case .internet: "wifi"
        case .tv: "tv"
        case .electricity: "bolt"
        case .rent: "house"
        case .leasing: "car"
        case .gym: "figure.run"
        case .streaming: "play.rectangle"
        case .membership: "person.crop.rectangle"
        case .other: "doc.plaintext"
        }
    }
}

nonisolated extension Recurrence {
    var title: String {
        switch self {
        case .oneTime: String(localized: "One-Time")
        case .monthly: String(localized: "Monthly")
        case .quarterly: String(localized: "Quarterly")
        case .yearly: String(localized: "Yearly")
        }
    }

    /// After an amount: "/ mo".
    var per: String {
        switch self {
        case .oneTime: ""
        case .monthly: String(localized: "/ mo")
        case .quarterly: String(localized: "/ qtr")
        case .yearly: String(localized: "/ yr")
        }
    }
}

extension Categories {
    /// The built-in categories' names as shown. Written out here, not looked up by the stored English text, so the
    /// String Catalog sees every one of them (S-055).
    private static let names: [String: LocalizedStringResource] = [
        "Rent": "Rent", "Bills": "Bills", "Health insurance": "Health insurance", "Other insurance": "Other insurance",
        "Groceries": "Groceries", "Transport": "Transport", "Subscriptions": "Subscriptions", "Taxes": "Taxes",
        "Pillar 3a": "Pillar 3a", "Pension fund buy-in": "Pension fund buy-in", "Childcare": "Childcare",
        "Medical costs": "Medical costs", "Donations": "Donations", "Other": "Other",
        "Debt repayment": "Debt repayment",
        "Salary": "Salary", "Freelance": "Freelance", "Investments": "Investments",
    ]

    /// A category as shown: built-in ones are stored in English and shown in the app's language; the household's
    /// own as typed.
    static func display(_ category: String) -> String {
        names[category].map { String(localized: $0) } ?? category
    }

    /// What to store for a typed category: a built-in one typed in the app's language ("Lohn") is kept in English
    /// ("Salary"), so it still counts for taxes and reports.
    static func stored(_ typed: String) -> String {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = names.first { String(localized: $0.value).caseInsensitiveCompare(trimmed) == .orderedSame }
        return shown?.key ?? normalize(trimmed)
    }
}

extension ReminderLead {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .none: "No Reminder"
        case .atStart: "At the Start"
        case .fifteenMinutes: "15 Minutes Before"
        case .oneHour: "1 Hour Before"
        case .oneDay: "1 Day Before"
        case .twoDays: "2 Days Before"
        }
    }
}

extension ShoppingGroup {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .groceries: "Groceries"
        case .supplies: "Household Supplies"
        case .children: "Baby & Children"
        case .home: "Furniture & Appliances"
        case .clothes: "Clothes & Shoes"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .groceries: "basket"
        case .supplies: "bubbles.and.sparkles"
        case .children: "stroller"
        case .home: "sofa"
        case .clothes: "tshirt"
        case .other: "bag"
        }
    }
}
