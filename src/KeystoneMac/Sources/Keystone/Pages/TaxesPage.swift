import SwiftData
import SwiftUI
import KeystoneKit

/// Taxes: a tax year's income, deductions, assets and debts on 31 December, and the papers to collect (S-031).
struct TaxesPage: View {
    @Environment(AppModel.self) private var model
    // The report reads all of these; the page redraws when any changes.
    @Query private var entries: [Entry]
    @Query private var documents: [Document]
    @Query private var accounts: [Account]
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        let report = model.taxYearReport(model.taxYear)
        PageScroll {
            VStack(alignment: .leading, spacing: Space.lg) {
                if !report.isOver {
                    Label("\(String(report.year)) isn’t over yet: figures include what is planned until 31 December.", systemImage: "calendar")
                        .foregroundStyle(.secondary)
                }
                HStack(alignment: .top, spacing: Space.lg) {
                    VStack(alignment: .leading, spacing: Space.lg) {
                        TaxResultCard(year: report.year)
                        TaxSavingsCard(year: report.year)
                        ForEach(report.sections) { section in
                            TaxSectionCard(section: section)
                        }
                        let papers = model.taxDocuments(report.year)
                        if !papers.isEmpty { TaxDocumentsCard(documents: papers) }
                        GuideNote("Gathered from your entries, accounts and assets to help fill in the return. A guide, not tax advice.")
                    }
                    .gridProbe("sections", area: "taxes")
                    VStack(alignment: .leading, spacing: Space.lg) {
                        TaxBasisCard(year: report.year)
                        PapersCard(papers: report.papers)
                    }
                    .gridProbe("aside", area: "taxes-aside")
                    .frame(width: Layout.asideWidth)
                        .gridArea("taxes-aside", inset: 0)
                }
            }
            .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
            .padding(Space.margin)
            .gridArea("taxes")
        }
        .navigationTitle("Taxes")
        .navigationSubtitle(Text(verbatim: String(model.taxYear)))
        .toolbar {
            ToolbarItem {
                ControlGroup {
                    Button("Previous Year", systemImage: "chevron.left") { model.taxYear -= 1 }
                        .help("Show \(String(model.taxYear - 1))")
                    Button("Next Year", systemImage: "chevron.right") { model.taxYear += 1 }
                        .help("Show \(String(model.taxYear + 1))")
                        .disabled(model.taxYear >= Day.today.year + 1)
                }
            }
            ToolbarItem {
                Button("Copy Summary", systemImage: "doc.on.doc") { model.copyTaxSummary() }
                    .help("Copy the tax year as text (⇧⌘C)")
            }
        }
    }
}

private struct TaxSectionCard: View {
    let section: TaxSection

    var body: some View {
        DashboardCard(LocalizedStringKey(section.title)) {
            if section.lines.isEmpty {
                Text(section.empty).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(section.lines.enumerated()), id: \.element.id) { index, line in
                        if index > 0 { Divider() }
                        TaxLineRow(line: line)
                    }
                    if let total = section.total {
                        Divider()
                        HStack {
                            Text("Total").font(.body.weight(.semibold))
                            Spacer()
                            Text(Money.text(total)).font(.body.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(total < 0 ? Tone.negative : .primary)
                        }
                        .padding(.vertical, Space.sm)
                    }
                }
            }
        }
    }
}

private struct TaxLineRow: View {
    let line: TaxLine

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(line.label)
                if !line.detail.isEmpty {
                    Text(line.detail).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !line.note.isEmpty {
                    Label(line.note, systemImage: line.warns ? "exclamationmark.triangle" : "info.circle")
                        .font(.footnote)
                        .foregroundStyle(line.warns ? Tone.warning : .secondary)
                }
            }
            Spacer()
            Text(Money.text(line.amount))
                .monospacedDigit()
                .foregroundStyle(line.amount < 0 ? Tone.negative : .primary)
        }
        .padding(.vertical, Space.sm)
        .accessibilityElement(children: .combine)
    }
}

/// Certificates the return needs: ticked when a matching document is filed.
private struct PapersCard: View {
    @Environment(AppModel.self) private var model
    let papers: [TaxPaperItem]

    var body: some View {
        DashboardCard("Papers to Collect") {
            if papers.isEmpty {
                Text("Nothing to collect yet: add income, accounts or insurance first.").foregroundStyle(.secondary)
            } else {
                Text("\(papers.filter(\.found).count) of \(papers.count) in Documents")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: Space.md) {
                    ForEach(papers) { paper in
                        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                            Image(systemName: paper.found ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(paper.found ? Tone.income : .secondary)
                                .accessibilityLabel(paper.found ? "Found" : "Not found")
                            VStack(alignment: .leading, spacing: Space.xs) {
                                Text(paper.label)
                                if !paper.detail.isEmpty {
                                    Text(paper.detail).font(.callout).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                            if let document = paper.document {
                                Button("Open", systemImage: "arrow.up.forward.square") { model.open(document) }
                                    .labelStyle(.iconOnly)
                                    .buttonStyle(.borderless)
                                    .help("Open \(document.title)")
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
