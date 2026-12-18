import Foundation
import KeystoneKit

/// Something the household can ask for, worded for its members (S-081).
struct EntitlementLine: Identifiable {
    let item: Entitlement
    let detail: String
    /// The least it comes to a year; nil when that depends on the canton or the case.
    var yearly: Decimal?
    var id: String { item.id }
}

extension Entitlement {
    var title: LocalizedStringResource {
        switch self {
        case .premiumReduction: "Premium Reduction"
        case .familyAllowance: "Child Allowance"
        case .trainingAllowance: "Training Allowance"
        case .parentLeave: "Maternity and Parental Leave Pay"
        case .ahvGaps: "Missing AHV Years"
        case .lostPension: "Forgotten Pension Money"
        case .careCredits: "Care Credits"
        case .supplementaryBenefits: "Supplementary Benefits"
        }
    }

    /// The official page. It opens in the browser; nothing about the household goes with it.
    var page: URL? {
        let german = Locale.current.language.languageCode?.identifier == "de"
        let address = switch self {
        case .premiumReduction: "https://www.bag.admin.ch/de/krankenversicherung-praemienverbilligung"
        case .familyAllowance, .trainingAllowance: "https://www.ahv-iv.ch/p/6.08.d"
        case .parentLeave: german ? "https://www.ahv-iv.ch/p/6.04.d" : "https://www.ahv-iv.ch/p/6.04.e"
        case .ahvGaps: german ? "https://www.ahv-iv.ch/de/Formulare/Bestellung-Kontoauszug" : "https://www.ahv-iv.ch/en/Forms/Order-account-statement"
        case .lostPension: german ? "https://sfbvg.ch/aufgaben/suche-nach-guthaben" : "https://sfbvg.ch/en"
        case .careCredits: "https://www.ahv-iv.ch/p/1.03.d"
        case .supplementaryBenefits: "https://www.ahv-iv.ch/p/5.01.d"
        }
        return URL(string: address)
    }
}

extension AppModel {
    /// What fits the household and isn't checked yet.
    func openEntitlements(today: Day = .today) -> [EntitlementLine] {
        let members = self.members
        return Entitlement.allCases.compactMap { item in
            guard EntitlementLog.state(of: item, in: settings.entitlements, today: today) == .open else { return nil }
            let fits = item.fits(birthDates: members.map(\.birthDate), today: today)
            if let fits, fits.isEmpty { return nil }
            let names = (fits ?? []).map { members[$0].name }.formatted(.list(type: .and))
            let count = Decimal(fits?.count ?? 0)
            switch item {
            case .premiumReduction:
                return EntitlementLine(item: item, detail: String(localized: "Cantons lower health insurance premiums for low and middle incomes, and children’s the most. In many cantons you have to apply, some with a deadline. Ask your canton."))
            case .familyAllowance:
                return EntitlementLine(item: item, detail: String(localized: "For \(names): at least \(Money.text(Entitlement.childMinimum)) a month each until 16, more in some cantons. Check that it is on a parent’s payslip. Missing months are paid up to 5 years back."),
                                       yearly: count * Entitlement.childMinimum * 12)
            case .trainingAllowance:
                return EntitlementLine(item: item, detail: String(localized: "For \(names), while in training and at most until 25: at least \(Money.text(Entitlement.trainingMinimum)) a month each. Missing months are paid up to 5 years back."),
                                       yearly: count * Entitlement.trainingMinimum * 12)
            case .parentLeave:
                return EntitlementLine(item: item, detail: String(localized: "After the birth of \(names), a working mother is paid for 14 weeks and the other parent for 2, to take within 6 months. It can be claimed up to 5 years later."))
            case .ahvGaps:
                return EntitlementLine(item: item, detail: String(localized: "For \(names): each missing year lowers the pension by about 2.3%, and can be paid in only for the last 5 years. The account statement that shows gaps is free."))
            case .lostPension:
                return EntitlementLine(item: item, detail: String(localized: "Pension money from an earlier job can be left behind in a vested benefits account. A search at the Second Pillar Central Office is free."))
            case .careCredits:
                return EntitlementLine(item: item, detail: String(localized: "If you look after a relative who gets a helplessness allowance and lives close by, it counts for your AHV pension. You have to apply every year."))
            case .supplementaryBenefits:
                return EntitlementLine(item: item, detail: String(localized: "For \(names), if pension and income don’t cover the cost of living. It is a right, not welfare, and you have to apply for it."))
            }
        }
    }

    /// When the first of those checked comes back; nil when none does.
    func nextEntitlementCheck(today: Day = .today) -> Day? {
        Entitlement.allCases.compactMap { item in
            if case .checked(let again) = EntitlementLog.state(of: item, in: settings.entitlements, today: today) { again } else { nil }
        }.min()
    }

    private func changeEntitlements(_ lines: [String], _ name: String, notice: String) {
        let old = settings.entitlements
        settings.entitlements = lines
        save()
        registerUndo(name, notice: notice) { model in
            model.settings.entitlements = old
            model.save()
            model.notice = nil
        }
    }

    func markChecked(_ item: Entitlement, today: Day = .today) {
        let title = String(localized: item.title)
        let notice = item.recheckMonths.map { String(localized: "“\(title)” comes back on \(Formats.date(today.adding(months: $0)))") }
            ?? String(localized: "“\(title)” is checked")
        changeEntitlements(EntitlementLog.set(item, on: today, in: settings.entitlements), String(localized: "Mark as Checked"), notice: notice)
    }

    func doesNotApply(_ item: Entitlement) {
        changeEntitlements(EntitlementLog.set(item, on: nil, in: settings.entitlements), String(localized: "Doesn’t Apply"),
                           notice: String(localized: "Won’t show “\(String(localized: item.title))” again"))
    }

    func bringBackEntitlements() {
        changeEntitlements([], String(localized: "Show All Again"), notice: String(localized: "Everything shows again"))
    }
}
