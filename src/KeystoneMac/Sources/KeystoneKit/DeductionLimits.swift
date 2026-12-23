import Foundation

/// General deductions whose limits differ between the federation and each canton (S-088): contributions to political parties,
/// job training and support for people in need. Tax year 2026, from the federal tax administration's "Steuermäppchen"
/// (estv2.admin.ch/stp/sm: parteien, aus-weiterbildungskosten, unterstuetzungsabzug-e). Check yearly.
public struct DeductionLimits: Sendable, Equatable {
    /// The most that counts per return.
    public let parties: Double
    /// The most that counts per person.
    public let training: Double
    /// What counts for one person in need; 0 where the canton has no such deduction.
    public let support: Double
    /// Up to this much where the canton takes the support actually paid.
    var supportUpTo: Double?

    public static let federal = DeductionLimits(parties: 10_600, training: 13_000, support: 6_800)

    public static func canton(_ code: String) -> DeductionLimits { cantons[code] ?? federal }

    /// The support has to reach the deduction, or nothing counts.
    public func supportCounted(_ paid: Double) -> Double {
        if let supportUpTo { return paid >= support ? min(paid, supportUpTo) : 0 }
        return paid >= support ? support : 0
    }

    public func partiesCounted(_ paid: Double) -> Double { min(paid, parties) }

    /// People without a salary can deduct training too, so at least one person's limit applies.
    public func trainingCounted(_ paid: Double, earners: Int) -> Double { min(paid, training * Double(max(1, earners))) }

    /// Nidwalden caps parties and donations together at 20% of net income; the federation's limit stands in for it.
    /// Geneva and Zug take what was paid up to a maximum. Geneva's is the one for half a charge, as the full one
    /// depends on the supported person's income. Ticino has a least and a largest amount.
    private static let cantons: [String: DeductionLimits] = [
        "ZH": .init(parties: 10_500, training: 12_400, support: 2_800),
        "BE": .init(parties: 5_300, training: 12_500, support: 4_800),
        "LU": .init(parties: 5_600, training: 13_000, support: 2_800),
        "UR": .init(parties: 10_600, training: 13_000, support: 3_200),
        "SZ": .init(parties: 6_000, training: 16_000, support: 0),
        "OW": .init(parties: 10_000, training: 12_000, support: 2_400),
        "NW": .init(parties: 10_600, training: 12_800, support: 5_800),
        "GL": .init(parties: 10_600, training: 13_000, support: 2_100),
        "ZG": .init(parties: 20_000, training: 12_000, support: 0, supportUpTo: 3_400),
        "FR": .init(parties: 5_000, training: 12_000, support: 5_000),
        "SO": .init(parties: 20_600, training: 12_400, support: 2_100),
        "BS": .init(parties: 10_600, training: 19_100, support: 5_800),
        "BL": .init(parties: 10_000, training: 12_000, support: 2_000),
        "SH": .init(parties: 15_000, training: 12_000, support: 1_300),
        "AR": .init(parties: 10_000, training: 12_000, support: 0),
        "AI": .init(parties: 10_000, training: 12_000, support: 0),
        "SG": .init(parties: 10_700, training: 13_000, support: 0),
        "GR": .init(parties: 10_000, training: 13_000, support: 5_500),
        "AG": .init(parties: 10_000, training: 18_000, support: 2_600),
        "TG": .init(parties: 10_000, training: 13_000, support: 2_700),
        "TI": .init(parties: 10_600, training: 10_700, support: 5_900, supportUpTo: 11_500),
        "VD": .init(parties: 10_100, training: 12_000, support: 3_400),
        "VS": .init(parties: 20_930, training: 12_550, support: 2_510),
        "NE": .init(parties: 5_200, training: 12_400, support: 3_100),
        "GE": .init(parties: 10_000, training: 12_791, support: 0, supportUpTo: 6_849),
        "JU": .init(parties: 10_600, training: 12_000, support: 2_400),
    ]
}
