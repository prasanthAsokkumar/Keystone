import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers
import KeystoneKit

extension AppModel {
    /// The calendar year the current financial year starts in.
    var currentReportStartYear: Int {
        FinancialYear.start(containing: .today, startMonth: settings.financialYearStartMonth).year
    }

    var shownReportStartYear: Int { reportStartYear ?? currentReportStartYear }

    func yearReport(startYear: Int? = nil, today: Day = .today, ledger: Ledger? = nil) -> YearReport {
        YearReport.build((ledger ?? self.ledger(today: today)).records, startYear: startYear ?? shownReportStartYear,
                         startMonth: settings.financialYearStartMonth, today: today)
    }

    /// All categories, the most spent in the last 12 months first: gives each its color on every pie (S-086).
    func spendingRanking(today: Day = .today, ledger: Ledger? = nil) -> [String] {
        let days = SpendingPeriod.year.days(today: today)
        return SpendingSplit.categories((ledger ?? self.ledger(today: today)).records, from: days.from, to: days.to).map(\.name)
    }

    /// "2026", or "2026/27" for a year that doesn't start in January.
    func yearLabel(_ report: YearReport) -> String {
        report.start.month == 1 ? String(report.start.year)
            : "\(report.start.year)/\(String(format: "%02d", (report.start.year + 1) % 100))"
    }

    func stepReportYear(by step: Int) {
        let next = shownReportStartYear + step
        reportStartYear = next == currentReportStartYear ? nil : next
    }

    /// Taxes and Transactions ▸ Year step through years (Option-Command-[ and ]).
    var hasYears: Bool { sidebar == .taxes || (sidebar == .transactions && transactionsTab == .year) }

    func stepYear(by step: Int) {
        if sidebar == .taxes { taxYear = min(taxYear + step, Day.today.year + 1) } else { stepReportYear(by: step) }
    }

    // MARK: Export

    /// Every booking of the year: one row per time an entry falls in it.
    func yearCSV(startYear: Int? = nil) -> Data {
        // One ledger for the report and the lookups: record ids are positions in its entries.
        let ledger = ledger()
        let report = yearReport(startYear: startYear, ledger: ledger)
        let accountNames = Dictionary(uniqueKeysWithValues: ledger.accounts.enumerated().map { ($0.offset + 1, $0.element.name) })
        let main = ledger.accounts.first?.name ?? ""
        let members = ledger.entries
        let header = [String(localized: "Date"), String(localized: "Description"), String(localized: "Category"),
                      String(localized: "Type"), String(localized: "Amount"), String(localized: "Account"), String(localized: "Member"),
                      String(localized: "Planned")]
        let rows = report.occurrences.map { occurrence -> [String] in
            let entry = occurrence.entry
            let member = entry.isDebtPayment || entry.id >= members.count ? nil : members[entry.id].member
            return [Csv.date(occurrence.date), entry.description, Categories.display(entry.category),
                    entry.isIncome ? String(localized: "Income") : String(localized: "Expense"),
                    Csv.amount(occurrence.signedAmount),
                    entry.accountID.flatMap { accountNames[$0] } ?? main,
                    member?.name ?? "",
                    occurrence.date > .today ? String(localized: "Yes") : ""]
        }
        return Csv.data(header: header, rows: rows)
    }

    /// A one-page PDF of the year: the three figures, the months and where the money went.
    func yearPDF(_ report: YearReport) -> Data {
        let page = CGSize(width: 595, height: 842) // grid: ok, A4 paper in points
        let renderer = ImageRenderer(content: YearSummaryPage(report: report, label: yearLabel(report)).frame(width: page.width, height: page.height))
        let data = NSMutableData()
        renderer.render { _, draw in
            var box = CGRect(origin: .zero, size: page)
            guard let consumer = CGDataConsumer(data: data as CFMutableData),
                  let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return }
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
            context.closePDF()
        }
        return data as Data
    }

    func exportYear(asPDF: Bool) {
        guard !isRestricted else { return }
        let report = yearReport()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [asPDF ? .pdf : .commaSeparatedText]
        panel.nameFieldStringValue = asPDF ? String(localized: "Keystone \(yearLabel(report).replacingOccurrences(of: "/", with: "-")) Summary.pdf")
            : String(localized: "Keystone \(yearLabel(report).replacingOccurrences(of: "/", with: "-")) Bookings.csv")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try (asPDF ? yearPDF(report) : yearCSV()).write(to: url)
            notice = Notice(text: String(localized: "Exported “\(url.lastPathComponent)”"))
        } catch {
            notice = Notice(text: String(localized: "Could not export: \(error.localizedDescription)"))
        }
    }
}
