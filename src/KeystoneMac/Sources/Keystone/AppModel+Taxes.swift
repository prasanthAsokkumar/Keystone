import AppKit
import Foundation
import SwiftData
import KeystoneKit

/// One line of a tax year card: what, who or why, how much, and a note when something needs care.
struct TaxLine: Identifiable {
    let id = UUID()
    let label: String
    var detail: String = ""
    let amount: Decimal
    var note: String = ""
    var warns = false
    /// Counts in the tax estimate's income after deductions; premiums fall under a capped flat deduction.
    var inEstimate = true
}

struct TaxSection: Identifiable {
    let id: String
    let title: String
    let lines: [TaxLine]
    let total: Decimal?
    let empty: String
}

/// A certificate the tax return needs, and the filed document that is it.
struct TaxPaperItem: Identifiable {
    let id = UUID()
    let label: String
    let detail: String
    let document: Document?
    var found: Bool { document != nil }
}

/// The year's figures the tariffs need (S-077).
struct TaxFacts {
    var salaries: [(member: Member?, amount: Decimal)] = []
    var otherIncome: Decimal = 0
    /// Everything deductible but childcare and premiums, which have caps of their own.
    var deductions: Decimal = 0
    var childcare: Decimal = 0
    var commuting: Decimal = 0
    var meals: Decimal = 0
    /// Paid for these three; their limits differ between canton and federation (S-088).
    var training: Decimal = 0
    var parties: Decimal = 0
    var inNeed: Decimal = 0
    var premiums: Decimal = 0
    var rent: Decimal = 0
    var wealth: Decimal = 0
}

/// Everything gathered for one tax year (S-031).
struct TaxYearReport {
    let year: Int
    let isOver: Bool
    let income: TaxSection
    let deductions: TaxSection
    let assets: TaxSection
    let papers: [TaxPaperItem]
    let facts: TaxFacts

    var sections: [TaxSection] { [income, deductions, assets] }

    var title: String { String(localized: "Tax year \(String(year))") }

    /// The year as plain text, to paste wherever the tax return is prepared.
    var summaryText: String {
        var text = [title]
        for section in sections where !section.lines.isEmpty {
            text += ["", section.title]
            for line in section.lines {
                text.append("  \(line.label): \(Money.text(line.amount))\(line.detail.isEmpty ? "" : "  (\(line.detail))")")
            }
            if let total = section.total { text.append("  \(String(localized: "Total")): \(Money.text(total))") }
        }
        if !papers.isEmpty {
            text += ["", String(localized: "Papers to collect")]
            text += papers.map { "  [\($0.found ? "x" : " ")] \($0.label)" }
        }
        return text.joined(separator: "\n") + "\n"
    }
}

extension AppModel {
    /// `leavingOut` is a deduction entered by hand to do without, to see what it saves.
    func taxYearReport(_ year: Int, today: Day = .today, leavingOut: TaxExtra? = nil) -> TaxYearReport {
        let start = Day(year, 1, 1), end = Day(year, 12, 31)
        let entries = fetch(Entry.self).filter { $0.kind != .transfer }
        func name(_ member: Member?) -> String { member?.name ?? String(localized: "Household") }
        /// Per member (shared under nil), what entries matching `match` came to in the year.
        func byMember(_ match: (Entry) -> Bool) -> [(member: Member?, amount: Decimal)] {
            var sums: [(member: Member?, amount: Decimal)] = []
            for entry in entries where match(entry) {
                let amount = entry.total(from: start, to: end)
                guard amount != 0 else { continue }
                if let index = sums.firstIndex(where: { $0.member === entry.member }) { sums[index].amount += amount }
                else { sums.append((entry.member, amount)) }
            }
            return sums.sorted { name($0.member).localizedStandardCompare(name($1.member)) == .orderedAscending }
        }
        func split(_ sums: [(member: Member?, amount: Decimal)]) -> String {
            sums.count <= 1 ? "" : sums.map { "\(name($0.member)) \(Money.text($0.amount))" }.joined(separator: " · ")
        }
        func expenses(_ category: String) -> [(member: Member?, amount: Decimal)] {
            byMember { $0.kind == .expense && $0.category == category }
        }

        // Income
        var income: [TaxLine] = []
        let salary = byMember { $0.kind == .income && $0.category == "Salary" }
        for sum in salary {
            income.append(TaxLine(label: String(localized: "Salary · \(name(sum.member))"),
                                  detail: String(localized: "Net salary paid out; your salary certificate shows the gross figures."),
                                  amount: sum.amount))
        }
        let other = byMember { $0.kind == .income && $0.category != "Salary" }
        if !other.isEmpty {
            income.append(TaxLine(label: String(localized: "Other income"), detail: split(other), amount: other.reduce(0) { $0 + $1.amount }))
        }
        let incomeTotal = income.reduce(Decimal(0)) { $0 + $1.amount }

        // Deductions
        var deductions: [TaxLine] = []
        var beforeMedical = Decimal(0)
        let accounts = pensionAccounts
        for sum in expenses(SwissPension.pillar3aCategory) {
            let hasFund = accounts.contains { $0.member === sum.member && $0.pillar == .pensionFund }
            let limit = SwissPension.pillar3aLimit(year: year, hasPensionFund: hasFund)
            let deductible = TaxRules.pillar3aDeductible(paid: sum.amount, limit: limit)
            beforeMedical += deductible
            deductions.append(TaxLine(label: String(localized: "Pillar 3a · \(name(sum.member))"),
                                      detail: String(localized: "Limit \(Money.text(limit))"), amount: deductible,
                                      note: sum.amount > limit ? String(localized: "\(Money.text(sum.amount)) was paid; only the limit can be deducted.") : "",
                                      warns: sum.amount > limit))
        }
        func addCategory(_ category: String, _ label: String, _ note: String) {
            let sums = expenses(category)
            guard !sums.isEmpty else { return }
            let amount = sums.reduce(Decimal(0)) { $0 + $1.amount }
            beforeMedical += amount
            deductions.append(TaxLine(label: label, detail: split(sums), amount: amount, note: note))
        }
        addCategory("Pension fund buy-in", String(localized: "Pension fund buy-ins"),
                    String(localized: "Fully deductible. Withdrawing capital within 3 years undoes the deduction."))
        addCategory("Childcare", String(localized: "Childcare costs"), String(localized: "Deductible up to a limit set by your canton."))
        let interest = debts.map { (shownName(of: $0), $0.plan.interest(inYear: year)) }.filter { $0.1 > 0 }
        if !interest.isEmpty {
            let amount = interest.reduce(Decimal(0)) { $0 + $1.1 }
            beforeMedical += amount
            deductions.append(TaxLine(label: String(localized: "Interest on debts"),
                                      detail: interest.map { "\($0.0) \(Money.text($0.1))" }.joined(separator: " · "),
                                      amount: amount, note: String(localized: "Deductible as debt interest.")))
        }
        // Entered by hand, as no booking says them (S-078).
        let extras = taxExtras(year).filter { $0.key != leavingOut }
        let canton = taxCommune?.canton
        var limited = Decimal(0)
        for kind in TaxExtra.allCases {
            guard let amount = extras[kind] else { continue }
            let counted = kind.counted(amount, earners: salary.count, canton: canton)
            beforeMedical += counted
            if kind.hasLimitsByCanton { limited += counted }
            deductions.append(TaxLine(label: String(localized: kind.title), detail: String(localized: "Entered under Ways to Pay Less Tax"), amount: counted,
                                      note: counted < amount ? String(localized: "\(Money.text(amount)) was entered; only part of it can be deducted.") : ""))
        }
        let medical = expenses("Medical costs")
        var medicalCounted = Decimal(0)
        if !medical.isEmpty {
            // What the health insurer paid back wasn't a cost (S-080), and costs of a disability already count in full (S-088).
            let costs = max(0, medical.reduce(Decimal(0)) { $0 + $1.amount } - claimsPaidBack(in: year) - (extras[.disability] ?? 0))
            let net = incomeTotal - beforeMedical
            medicalCounted = TaxRules.medicalDeductible(costs: costs, netIncome: net)
            deductions.append(TaxLine(label: String(localized: "Medical costs"),
                                      detail: String(localized: "\(Money.text(costs)) paid, of which the part above \(Money.text(TaxRules.medicalThreshold(netIncome: net))) counts"),
                                      amount: medicalCounted,
                                      note: String(localized: "Only the part above 5% of net income can be deducted.")))
        }
        let donations = expenses("Donations")
        if !donations.isEmpty {
            deductions.append(TaxLine(label: String(localized: "Donations"), detail: split(donations),
                                      amount: TaxRules.donationsDeductible(paid: donations.reduce(0) { $0 + $1.amount }, netIncome: incomeTotal - beforeMedical - medicalCounted),
                                      note: String(localized: "Deductible from CHF 100, up to 20% of net income.")))
        }
        let premiums = expenses("Health insurance")
        if !premiums.isEmpty {
            deductions.append(TaxLine(label: String(localized: "Health insurance premiums"), detail: split(premiums),
                                      amount: premiums.reduce(0) { $0 + $1.amount },
                                      note: String(localized: "Part of the flat insurance deduction, which has a cap."), inEstimate: false))
        }

        // Assets and debts on 31 December
        let ledger = ledger(today: today)
        var assets: [TaxLine] = []
        for account in ledger.accounts {
            assets.append(TaxLine(label: account.name, detail: account.iban.isEmpty ? account.kind.title : account.iban,
                                  amount: ledger.balance(of: account, on: end)))
        }
        for asset in self.assets {
            let value = asset.value(on: end)
            guard value != 0, let asOf = asset.values.filter({ $0.date <= end }).map(\.date).max() else { continue }
            assets.append(TaxLine(label: asset.name,
                                  detail: String(localized: "\(String(localized: asset.kind.title)) · value from \(Formats.date(asOf))"),
                                  amount: value,
                                  note: asset.kind == .property ? String(localized: "Declare property at its tax value (Steuerwert), not what it would sell for.")
                                      : asOf.year < year ? String(localized: "Enter its value on 31 December for the tax return.") : "",
                                  warns: asOf.year < year))
        }
        for debt in debts {
            let owed = debt.plan.owed(on: end)
            if owed > 0 { assets.append(TaxLine(label: String(localized: "Debt: \(shownName(of: debt))"), amount: -owed)) }
        }

        let sections = (
            TaxSection(id: "income", title: String(localized: "Income"), lines: income, total: income.isEmpty ? nil : incomeTotal,
                       empty: String(localized: "No income recorded for this year.")),
            TaxSection(id: "deductions", title: String(localized: "Deductions to Claim"), lines: deductions, total: nil,
                       empty: String(localized: "No deductions recorded. Use the categories Pillar 3a, Pension fund buy-in, Childcare, Medical costs and Donations for them.")),
            TaxSection(id: "assets", title: String(localized: "Assets and Debts on 31 December"), lines: assets,
                       total: assets.isEmpty ? nil : assets.reduce(0) { $0 + $1.amount },
                       empty: String(localized: "No accounts, assets or debts yet."))
        )
        func sum(_ category: String) -> Decimal { expenses(category).reduce(0) { $0 + $1.amount } }
        let childcare = sum("Childcare")
        let commuting = extras[.commuting] ?? 0, meals = TaxExtra.meals.counted(extras[.meals] ?? 0, earners: salary.count, canton: canton)
        let countedCommuting = TaxExtra.commuting.counted(commuting, earners: salary.count, canton: canton)
        let facts = TaxFacts(salaries: salary, otherIncome: other.reduce(0) { $0 + $1.amount },
                             deductions: deductions.filter(\.inEstimate).reduce(0) { $0 + $1.amount } - childcare - countedCommuting - meals - limited,
                             childcare: childcare, commuting: commuting, meals: meals, training: extras[.training] ?? 0,
                             parties: extras[.parties] ?? 0, inNeed: extras[.inNeed] ?? 0, premiums: sum("Health insurance"), rent: sum("Rent"), wealth: assets.reduce(0) { $0 + $1.amount })
        return TaxYearReport(year: year, isOver: today > end, income: sections.0, deductions: sections.1, assets: sections.2,
                             papers: taxPapers(year: year, salaried: salary.map(\.member), buyIns: deductions.contains { $0.label == String(localized: "Pension fund buy-ins") },
                                               premiums: !premiums.isEmpty, accounts: ledger.accounts), facts: facts)
    }

    /// The certificates the return needs, ticked when a filed document's title, sender or notes say what it is.
    private func taxPapers(year: Int, salaried: [Member?], buyIns: Bool, premiums: Bool, accounts: [Account]) -> [TaxPaperItem] {
        let documents = fetch(Document.self)
        let members = fetch(Member.self)
        func memberID(_ member: Member?) -> Int? { member.flatMap { m in members.firstIndex { $0 === m } } }
        let papers = documents.enumerated().map { index, document in
            TaxPaper(id: index, date: document.date, words: "\(document.title) \(document.sender) \(document.notes)",
                     memberID: memberID(document.member), kind: document.kind)
        }
        func find(_ words: [String], _ match: @escaping (TaxPaper) -> Bool = { _ in true }) -> Document? {
            TaxPapers.find(papers, year: year, words: words, where: match).map { documents[$0.id] }
        }
        var items: [TaxPaperItem] = []
        for member in salaried {
            let id = memberID(member)
            items.append(TaxPaperItem(label: String(localized: "Salary certificate · \(member?.name ?? String(localized: "Household"))"),
                                      detail: String(localized: "Lohnausweis, from the employer in January"),
                                      document: find(TaxPapers.salaryWords) { $0.memberID == id }))
        }
        for account in pensionAccounts where account.pillar == .pillar3a {
            items.append(TaxPaperItem(label: String(localized: "Pillar 3a certificate · \(account.name)"),
                                      detail: account.member?.name ?? "",
                                      document: find([account.name]) { $0.kind == .statement }))
        }
        if buyIns {
            items.append(TaxPaperItem(label: String(localized: "Pension fund buy-in confirmation"), detail: "",
                                      document: find(TaxPapers.buyInWords)))
        }
        for account in accounts where account.kind != .cash {
            items.append(TaxPaperItem(label: String(localized: "Year-end statement · \(account.name)"),
                                      detail: String(localized: "Steuerauszug or Zinsausweis from the bank"),
                                      document: find(TaxPapers.bankWords + [account.name]) { $0.kind == .statement }))
        }
        if premiums || policies.contains(where: { $0.kind == .healthBasic }) {
            items.append(TaxPaperItem(label: String(localized: "Health insurance premium statement"),
                                      detail: String(localized: "From your health insurer"), document: find(TaxPapers.premiumWords)))
        }
        return items
    }

    // MARK: Estimate (S-032)

    var taxAssessments: [Int: Decimal] {
        Dictionary(settings.taxAssessments.map { ($0.year, $0.amount) }, uniquingKeysWith: { _, last in last })
    }

    func setTaxAssessment(_ amount: Decimal?, for year: Int) {
        settings.taxAssessments.removeAll { $0.year == year }
        if let amount, amount > 0 { settings.taxAssessments.append(TaxAssessment(year: year, amount: amount)) }
        save()
    }

    func setTaxRate(_ percent: Decimal?) {
        settings.taxRate = percent.flatMap { $0 > 0 ? $0 : nil }
        save()
    }

    /// A year's income minus the deductions the estimate counts.
    func taxable(_ year: Int) -> Decimal {
        let report = taxYearReport(year)
        let deductions = report.deductions.lines.filter(\.inEstimate).reduce(Decimal(0)) { $0 + $1.amount }
        return max(0, (report.income.total ?? 0) - deductions)
    }

    /// Tax payments (expenses in Taxes) booked for the year, and how much of it is paid by today.
    func taxPayments(_ year: Int, today: Day = .today) -> (booked: Decimal, paid: Decimal) {
        let payments = fetch(Entry.self).filter { $0.kind == .expense && $0.category == "Taxes" }
        let start = Day(year, 1, 1), end = Day(year, 12, 31)
        return (payments.reduce(0) { $0 + $1.total(from: start, to: end) },
                today < start ? 0 : payments.reduce(0) { $0 + $1.total(from: start, to: min(today, end)) })
    }

    func taxEstimate(_ year: Int) -> TaxEstimate? {
        var cache: [Int: Decimal] = [:]
        let tariff = taxBreakdown(year).map { (total: Decimal($0.total), year: TaxTariffs.shared.year) }
        return TaxEstimate.make(year: year, assessments: taxAssessments, handRate: settings.taxRate, tariff: tariff, paid: taxPayments(year).booked) { y in
            if let known = cache[y] { return known }
            let value = taxable(y)
            cache[y] = value
            return value
        }
    }

    /// Bills and papers about tax: naming tax, Steuer or impôt, newest first.
    func taxDocuments(_ year: Int) -> [Document] {
        let window = TaxPapers.window(year: year)
        return fetch(Document.self)
            .filter { window.contains($0.date) && Drops.isTax(section: $0.section, guessed: TaxPapers.isAboutTax("\($0.title) \($0.sender)")) }
            .sorted { $0.date > $1.date }
    }

    /// Puts the tax year on the clipboard as plain text.
    func copyTaxSummary(to pasteboard: NSPasteboard = .general) {
        let report = taxYearReport(taxYear)
        pasteboard.clearContents()
        pasteboard.setString(report.summaryText, forType: .string)
        notice = Notice(text: String(localized: "Copied. Paste it wherever you prepare your tax return."))
    }
}
