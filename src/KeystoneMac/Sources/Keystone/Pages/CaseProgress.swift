import SwiftData
import SwiftUI
import KeystoneKit

/// A case whose letter is out (S-066): when it went, when to chase the answer, and what came back.
struct CaseProgress: View {
    @Environment(AppModel.self) private var model
    let handled: HandledCase
    @State private var end = Date.now

    var body: some View {
        Form {
            Section("Letter") {
                if let first = handled.firstSentOn {
                    LabeledContent("First Letter", value: Formats.date(first))
                    LabeledContent("Reminder Sent", value: Formats.date(handled.sentOn ?? first))
                } else {
                    DatePicker("Sent On", selection: day(\.sentOn), displayedComponents: .date)
                }
                if handled.isOpen {
                    DatePicker("Follow Up On", selection: day(\.followUpOn), displayedComponents: .date)
                }
            }
            Section {
                let papers = model.answerCandidates(for: handled)
                Picker("Their Answer", selection: answer) {
                    Text("None yet").tag(PersistentIdentifier?.none)
                    ForEach(listed(papers)) { Text("\($0.title) · \(Formats.date($0.date))").tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                if let paper = handled.answer, model.filer.exists(paper.path) {
                    Button("Open Their Answer") { model.open(paper) }
                }
                if handled.isOpen, let paper = model.possibleAnswer(to: handled) {
                    LabeledContent {
                        Button("Yes, Use It") { answer.wrappedValue = paper.persistentModelID }
                    } label: {
                        Text("Is “\(paper.title)” the answer?")
                    }
                }
            } header: {
                Text("Answer")
            } footer: {
                if handled.isOpen {
                    Text("File their letter under Documents and Keystone suggests it here.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if handled.isOpen { settleSection } else { reopenSection }
        }
        .formStyle(.grouped)
        .onAppear { end = (handled.date ?? fallbackEnd).date() }
    }

    private var settleSection: some View {
        Section {
            if handled.kind.isCancellation {
                DatePicker("Ends On", selection: $end, displayedComponents: .date)
            }
            Button(handled.kind.isCancellation ? "They Confirmed" : "They Agreed") {
                model.settle(handled, end: handled.kind.isCancellation ? Day(end) : nil)
            }
            Button("Write a Reminder…") { model.chase(handled) }
            Button("Close Without Result") { model.closeCase(handled) }
        } header: {
            Text("What Happened?")
        } footer: {
            Text(effect).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var reopenSection: some View {
        Section {
            LabeledContent("Result", value: handled.outcome == .accepted ? String(localized: "Settled") : String(localized: "Closed"))
            Button("Open Again") { model.reopen(handled) }
        }
    }

    /// What confirming changes, said before it is pressed.
    private var effect: LocalizedStringKey {
        switch handled.kind {
        case .cancelPolicy where handled.policy != nil: "Confirming ends the policy and its premium in your expenses on that day."
        case .cancelContract where handled.contract != nil: "Confirming ends the contract and its cost in your expenses on that day."
        case .instalments where handled.bill?.isOpenBill == true: "Agreeing splits the bill into \(handled.parts) parts, each with its own due date."
        default: "Settling moves the case to Settled Cases."
        }
    }

    private var fallbackEnd: Day {
        Deadlines.earliestEnd(noticeMonths: handled.contract?.noticeMonths ?? handled.policy?.noticeMonths ?? 1, today: handled.sentOn ?? .today)
    }

    private func listed(_ papers: [Document]) -> [Document] {
        guard let current = handled.answer, !papers.contains(where: { $0 === current }) else { return papers }
        return [current] + papers
    }

    private var answer: Binding<PersistentIdentifier?> {
        Binding { handled.answer?.persistentModelID } set: { handled.answer = model.document($0); model.save() }
    }

    private func day(_ path: ReferenceWritableKeyPath<HandledCase, Day?>) -> Binding<Date> {
        Binding { (handled[keyPath: path] ?? .today).date() } set: { handled[keyPath: path] = Day($0); model.save() }
    }
}
