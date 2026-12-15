import AppKit
import QuickLookThumbnailing
import SwiftUI
import KeystoneKit

/// Handle It ▸ Inbox (S-068): the day's mail, read and prepared. Approve files a paper and does what is ticked.
struct InboxTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let _ = model.dataVersion // cases and members the rows name may change
        let reading = model.mail.filter(\.isReading)
        let ready = model.readyMail
        let look = model.mail.filter { !$0.isReading && !$0.isReady }
        if model.mail.isEmpty {
            ContentUnavailableView {
                Label("Nothing to Approve", systemImage: "tray")
            } description: {
                Text("Scan letters into the inbox folder, or drop files here. Keystone reads each one and prepares what to do with it.")
            } actions: {
                Button("Show Inbox Folder") { model.showInboxInFinder() }
                if model.ai == nil { Button("Turn On the Local AI…") { openAISettings() } }
            }
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: Space.xl) {
                    if !ready.isEmpty {
                        DashboardCard("Ready") {
                            Button("Approve All") { model.approve(model.readyMail) }
                                .buttonStyle(.borderedProminent)
                                .help("File these papers and do everything ticked (Option-Command-O)")
                        } content: { rows(ready) }
                            .gridProbe("ready", area: "inboxTab")
                    }
                    if !look.isEmpty {
                        DashboardCard("Needs a Look") { rows(look) }
                            .gridProbe("look", area: "inboxTab")
                    }
                    if !reading.isEmpty {
                        DashboardCard("Being Read") {
                            ForEach(reading) { item in
                                HStack(spacing: Space.sm) {
                                    ProgressView().controlSize(.small)
                                    Text(item.file.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                }
                            }
                        }
                        .gridProbe("reading", area: "inboxTab")
                    }
                    footer
                        .gridProbe("note", area: "inboxTab")
                }
                .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                .padding(Space.margin)
                .gridArea("inboxTab")
            }
        }
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            if model.ai == nil {
                Text("Without the local AI, Keystone reads only QR-bills and companies it knows.")
                Button("Turn On the Local AI…") { openAISettings() }.buttonStyle(.link)
            } else {
                Text("Read by the local AI on this Mac. Nothing is filed or changed before you approve it, and Keystone never pays or sends anything.")
            }
            Spacer()
            Button("Show Inbox Folder") { model.showInboxInFinder() }.buttonStyle(.link)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    private func rows(_ items: [MailItem]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider() }
                MailRow(item: item)
            }
        }
    }

    private func openAISettings() {
        model.settingsTab = .documents
        openSettings()
    }
}

private struct MailRow: View {
    @Environment(AppModel.self) private var model
    let item: MailItem

    var body: some View {
        HStack(alignment: .top, spacing: Space.lg) {
            PaperThumbnail(file: item.file)
            VStack(alignment: .leading, spacing: Space.sm) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(item.draft.title).font(.body.weight(.medium))
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                }
                ForEach(item.doubts, id: \.self) { doubt in
                    Label(doubt.text, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Tone.warning)
                }
                if let problem = item.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                }
                MailSteps(item: binding)
            }
            Spacer(minLength: Space.md)
            HStack(spacing: Space.sm) {
                Button("Edit") { model.edit(item) }
                    .help("Change how this paper is filed")
                Button("Approve") { model.approve([item]) }
                    .help("File this paper and do everything ticked")
                Menu {
                    items
                } label: {
                    Label("More", systemImage: "ellipsis").labelStyle(.iconOnly)
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.borderless)
                .help("Open the scan, read it again or delete it")
            }
            .fixedSize()
        }
        .padding(.vertical, Space.md)
        .contentShape(.rect)
        .contextMenu { items }
        .accessibilityElement(children: .contain)
    }

    /// "Bill · Zahnarztpraxis Basel · Anna Meier · 3 Dec 2026".
    private var detail: String {
        let draft = item.draft
        return [String(localized: draft.kind.title), draft.sender, model.member(draft.member)?.name ?? String(localized: "Household"),
                Formats.date(Day(draft.date))].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder
    private var items: some View {
        Button("Open Scan") { NSWorkspace.shared.open(item.file) }
        Button("Read Again") { model.readAgain(item) }
        Divider()
        Button("Delete", role: .destructive) { model.throwAway(item) }
    }

    private var binding: Binding<MailItem> {
        Binding { model.mail.first { $0.id == item.id } ?? item } set: { new in
            if let index = model.mail.firstIndex(where: { $0.id == new.id }) { model.mail[index] = new }
        }
    }
}

/// What approving does besides filing, each with a tick to take it off.
private struct MailSteps: View {
    @Environment(AppModel.self) private var model
    @Binding var item: MailItem

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            if item.draft.kind.isPayable, let amount = item.draft.amount, amount > 0 {
                Label(toPay(amount), systemImage: "banknote").monospacedDigit()
                Toggle("Add it to my expenses", isOn: $item.draft.addToExpenses)
                    .help("Leave this off when the payment comes in with a bank statement or is already a repeating expense.")
            }
            if let text = recordText { Toggle(text, isOn: $item.keepsRecord) }
            if !item.task.isEmpty { Toggle(taskText, isOn: $item.addsTask) }
            if let handled = model.handledCase(uuid: item.matter ?? UUID()) { answer(handled) }
        }
        .toggleStyle(.checkbox)
    }

    private func toPay(_ amount: Decimal) -> String {
        item.draft.hasDue ? String(localized: "To pay: \(Money.exact(amount)) by \(Formats.date(Day(item.draft.dueDate)))")
            : String(localized: "To pay: \(Money.exact(amount))")
    }

    private var taskText: String {
        item.taskDue.map { String(localized: "Add a task: \(item.task), by \(Formats.date($0))") } ?? String(localized: "Add a task: \(item.task)")
    }

    private var recordText: String? {
        if let policy = item.policy {
            let kind = String(localized: (InsurancePapers.kind(policy.subkind) ?? .other).title)
            guard let cost = policy.cost else { return String(localized: "Keep it as a policy under Insurance (\(kind))") }
            return String(localized: "Keep it as a policy under Insurance (\(kind)), with its premium of \(Money.exact(cost))\((policy.frequency ?? .monthly).everyText) in your expenses")
        }
        switch item.record {
        case .contract(let draft)?:
            let name = "\(draft.provider) (\(String(localized: draft.kind.title)))"
            let end = draft.hasTermEnd ? String(localized: ", running until \(Formats.date(Day(draft.termEnd)))") : ""
            return (draft.editing == nil ? String(localized: "Add the contract with \(name)") : String(localized: "Update the contract with \(name)")) + end
        case .date(let draft)?:
            let name = draft.title.isEmpty ? String(localized: draft.kind.title) : draft.title
            let date = Formats.date(Day(draft.date))
            return draft.editing == nil ? String(localized: "Add an important date: \(name), \(date)") : String(localized: "Update the important date: \(name), \(date)")
        case .warranty(let draft)?:
            return String(localized: "Add the warranty for \(draft.item), until \(Formats.date(draft.until))")
        case nil: return nil
        }
    }

    @ViewBuilder
    private func answer(_ handled: HandledCase) -> some View {
        Toggle("It answers your case with \(handled.recipient) (\(handled.kind.title))", isOn: $item.answersCase)
        if item.answersCase {
            VStack(alignment: .leading, spacing: Space.sm) {
                Picker("Their Answer", selection: $item.verdict) {
                    Text("They say yes").tag(AnswerVerdict.confirmed)
                    Text("They say no").tag(AnswerVerdict.refused)
                    Text("Not clear").tag(AnswerVerdict.unclear)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                if item.verdict == .confirmed, item.end != nil {
                    DatePicker("Ends On", selection: end, displayedComponents: .date).fixedSize()
                    if let asked = handled.date, let end = item.end, Day(end) != asked {
                        Text("You asked for \(Formats.date(asked)).").foregroundStyle(Tone.warning)
                    }
                }
                Text(effect(handled)).font(.callout).foregroundStyle(.secondary)
            }
            .padding(.leading, Space.xl)
        }
    }

    private var end: Binding<Date> {
        Binding { item.end ?? .now } set: { item.end = $0; item.endIsGuess = false }
    }

    private func effect(_ handled: HandledCase) -> String {
        guard item.verdict == .confirmed else { return String(localized: "The case stays open, with this letter in it, for you to decide.") }
        if handled.kind.isCancellation, handled.policy != nil || handled.contract != nil {
            return String(localized: "Settles the case, and ends the contract and its payment on that day.")
        }
        if handled.kind == .instalments, handled.bill?.isOpenBill == true {
            return String(localized: "Settles the case and splits the bill into \(handled.parts) parts.")
        }
        return String(localized: "Settles the case.")
    }
}

/// The scan's first page, small; a click opens it.
private struct PaperThumbnail: View {
    @Environment(\.displayScale) private var scale
    let file: URL
    @State private var image: NSImage?

    var body: some View {
        Button { NSWorkspace.shared.open(file) } label: {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.xs).fill(.quaternary)
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "doc.text").font(.title2).foregroundStyle(.secondary)
                }
            }
            .frame(width: Layout.paperThumbWidth, height: Layout.paperThumbHeight)
            .clipShape(RoundedRectangle(cornerRadius: Radius.xs))
            .overlay { RoundedRectangle(cornerRadius: Radius.xs).strokeBorder(.separator) }
        }
        .buttonStyle(.plain)
        .help("Open the scan")
        .accessibilityLabel("Open Scan")
        .task(id: file) {
            let size = CGSize(width: Layout.paperThumbWidth, height: Layout.paperThumbHeight)
            let request = QLThumbnailGenerator.Request(fileAt: file, size: size, scale: scale, representationTypes: .thumbnail)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
        }
    }
}
