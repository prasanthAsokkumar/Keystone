import SwiftData
import SwiftUI
import KeystoneKit

/// A case (S-066): while it's a draft, the letter's fields beside the letter as it prints; once sent, the dates and the
/// answer beside it.
struct CaseSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let _ = model.dataVersion
        if let draft = model.caseSheet {
            let handled = model.handledCase(draft.editing)
            let isWriting = draft.chasing != nil || handled?.sentOn == nil && handled?.outcome == nil
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(draft.chasing == nil ? draft.kind.title : String(localized: "Reminder Letter"))
                            .font(.title3.weight(.semibold))
                        Text(subtitle(draft, handled)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding([.horizontal, .top], Space.xl)
                HStack(alignment: .top, spacing: 0) {
                    Group {
                        if isWriting {
                            CaseFields(draft: draft)
                        } else if let handled {
                            CaseProgress(handled: handled)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    LetterPreview(draft: draft, day: draft.chasing != nil ? .today : handled?.firstSentOn ?? handled?.sentOn ?? .today)
                        .padding([.trailing, .vertical], Space.xl)
                }
                Divider()
                footer(draft, handled, isWriting: isWriting)
                    .padding(Space.lg)
            }
            .frame(width: Layout.caseSheetWidth, height: Layout.caseSheetHeight)
            .noInitialFocus()
        }
    }

    private func subtitle(_ draft: CaseDraft, _ handled: HandledCase?) -> String {
        if let handled, draft.chasing == nil, handled.sentOn != nil || !handled.isOpen { return handled.stageText(today: .today) }
        guard let arriveBy = draft.arriveBy, draft.chasing == nil else {
            return String(localized: "Check the letter, sign it and post it. Keystone never sends anything itself.")
        }
        return String(localized: "Must arrive by \(Formats.date(arriveBy)): post it by \(Formats.date(max(CaseDates.postBy(arriveBy: arriveBy), .today))).")
    }

    private func footer(_ draft: CaseDraft, _ handled: HandledCase?, isWriting: Bool) -> some View {
        HStack {
            if let handled, draft.chasing == nil {
                Button("Delete", role: .destructive) { model.delete(handled) }
            }
            Menu("Letter") {
                Button("Print…") { model.printLetter(draft) }
                Button("Save as PDF…") { model.saveLetter(draft) }
                Button("Copy Text") { model.copyLetter(draft) }
                if let filed = handled?.letter, model.filer.exists(filed.path) {
                    Divider()
                    Button("Open Filed Letter") { model.open(filed) }
                }
            }
            .fixedSize()
            Spacer()
            if isWriting {
                Button("Cancel") { model.caseSheet = nil }
                    .keyboardShortcut(.cancelAction)
                if draft.chasing == nil {
                    Button("Save for Later") { model.saveCaseSheet() }
                        .keyboardShortcut("s")
                }
                Button("Mark as Sent") { model.markCaseSent() }
                    .buttonStyle(.borderedProminent)
                    .help("Choose this once you have posted the letter: Keystone files a copy and waits for the answer")
            } else {
                Button("Done") { model.caseSheet = nil }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// The letter as it prints, or its text to change by hand.
private struct LetterPreview: View {
    let draft: CaseDraft
    let day: Day

    var body: some View {
        LetterPage(draft: draft, day: day)
            .scaleEffect(Layout.letterScale, anchor: .topLeading)
            .frame(width: LetterPage.size.width * Layout.letterScale, height: LetterPage.size.height * Layout.letterScale,
                   alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: Radius.xs))
            .overlay(RoundedRectangle(cornerRadius: Radius.xs).strokeBorder(.separator))
            .accessibilityElement()
            .accessibilityLabel(Text("Letter"))
            .accessibilityValue(Text(draft.letter.subject + "\n" + draft.letter.body))
    }
}

private struct CaseFields: View {
    @Environment(AppModel.self) private var model
    let draft: CaseDraft

    var body: some View {
        let binding = Binding { model.caseSheet ?? draft } set: { model.caseSheet = $0 }
        Form {
            Section("Recipient") {
                TextField("Company or Office", text: binding.recipient)
                FormError(text: draft.recipientError, shown: draft.showErrors)
                TextField("Address", text: binding.recipientAddress, prompt: Text("Street, postcode and town"), axis: .vertical)
                    .lineLimit(2...4)
                Picker("Language", selection: binding.language) {
                    ForEach(LetterLanguage.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            if draft.chasing == nil { about(binding) }
            Section {
                TextField("Name", text: binding.senderName, prompt: Text("First and last name"))
                FormError(text: draft.senderError, shown: draft.showErrors)
                TextField("Address", text: binding.senderAddress, prompt: Text("Street, postcode and town"), axis: .vertical)
                    .lineLimit(2...4)
                FormError(text: draft.addressError, shown: draft.showErrors)
            } header: {
                Text("Sender")
            } footer: {
                Text("Kept for your next letters.").font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                DisclosureGroup("Change the Text Yourself") {
                    TextEditor(text: Binding { draft.letter.body } set: { if $0 != draft.letter.body { model.caseSheet?.ownText = $0 } })
                        .frame(minHeight: Layout.chartHeight)
                    if draft.ownText != nil {
                        Text("The fields above no longer change the text.").font(.footnote).foregroundStyle(.secondary)
                        Button("Use Keystone’s Text") { model.caseSheet?.ownText = nil }
                    }
                }
            } footer: {
                GuideNote(model.caseGuide(draft))
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.language) { if var changed = model.caseSheet { model.translateSubject(of: &changed); model.caseSheet = changed } }
    }

    private func about(_ binding: Binding<CaseDraft>) -> some View {
        Section("About") {
            TextField(draft.kind == .warrantyClaim ? "Item" : draft.kind == .taxExtension ? "Tax Year" : "Subject", text: binding.subject)
            FormError(text: draft.subjectError, shown: draft.showErrors)
            TextField(referenceTitle, text: binding.reference)
            if draft.kind.isCancellation {
                TextField("Person It Concerns", text: binding.concerns, prompt: Text("Only if it isn’t you"))
            }
            if draft.kind != .refund {
                Toggle(dateTitle, isOn: binding.hasDate)
                if draft.hasDate {
                    DatePicker("Date", selection: binding.date, displayedComponents: .date)
                }
            }
            if draft.kind == .disputeBill || draft.kind == .instalments {
                amountField("Amount", binding.amountText)
            }
            if draft.kind == .instalments {
                Stepper(value: binding.parts, in: 2...InstalmentPlan.maxParts) {
                    LabeledContent("Instalments", value: draft.parts.formatted())
                }
                DatePicker("First One On", selection: binding.paidOn, displayedComponents: .date)
            }
            if draft.kind == .refund || draft.kind == .warrantyClaim {
                amountField(draft.kind == .refund ? "Paid Too Much" : "Repair You Paid", binding.paidText)
                FormError(text: draft.paidError, shown: draft.showErrors)
                if draft.paid != nil {
                    Toggle("Say When You Paid", isOn: binding.hasPaidOn)
                    if draft.hasPaidOn { DatePicker("Paid On", selection: binding.paidOn, displayedComponents: .date) }
                }
            }
            TextField(detailsTitle, text: binding.details, prompt: Text(detailsPrompt), axis: .vertical)
                .lineLimit(2...6)
        }
    }

    private func amountField(_ title: LocalizedStringKey, _ text: Binding<String>) -> some View {
        TextField(title, text: text, prompt: Text("0.00")).multilineTextAlignment(.trailing).monospacedDigit()
    }

    private var referenceTitle: LocalizedStringKey {
        switch draft.kind {
        case .cancelPolicy: "Policy Number"
        case .cancelContract: "Customer Number"
        case .taxExtension: "Person Number"
        default: "Invoice Number"
        }
    }

    private var dateTitle: LocalizedStringKey {
        switch draft.kind {
        case .cancelPolicy, .cancelContract: "End On a Date"
        case .disputeBill, .instalments: "Bill Date"
        case .warrantyClaim: "Bought On"
        default: "More Time Until"
        }
    }

    private var detailsTitle: LocalizedStringKey {
        switch draft.kind {
        case .disputeBill: "What Is Wrong"
        case .warrantyClaim: "The Defect"
        default: "In Your Words"
        }
    }

    private var detailsPrompt: LocalizedStringKey {
        switch draft.kind {
        case .disputeBill: "The amount doesn’t match the offer…"
        case .warrantyClaim: "It no longer switches on…"
        default: "Optional, goes into the letter"
        }
    }
}
