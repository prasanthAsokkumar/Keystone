import SwiftData
import SwiftUI
import KeystoneKit

/// Add Insurance / Edit Insurance, in the inspector (S-017).
struct InsuranceForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var insurerFocused: Bool

    var body: some View {
        if let draft = model.insuranceForm {
            form(draft)
        }
    }

    private func form(_ draft: InsuranceDraft) -> some View {
        let binding = Binding { model.insuranceForm ?? draft } set: { model.insuranceForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Insurance" : "Edit Insurance") {
                TextField("Insurer", text: binding.insurer, prompt: Text("Helsana, Mobiliar…"))
                    .focused($insurerFocused)
                    .textInputSuggestions {
                        ForEach(PaperTopic.swissInsurers.filter { draft.insurer.isEmpty || $0.localizedCaseInsensitiveContains(draft.insurer) },
                                id: \.self) { Text($0).textInputCompletion($0) }
                    }
                error(draft.insurerError, draft)
                Picker("Type", selection: binding.kind) {
                    ForEach(InsuranceKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Member", selection: binding.member) {
                    if !model.isRestricted { Text("Household").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
            }
            Section("Premium") {
                TextField("Premium", text: binding.premiumText, prompt: Text("0.00"))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                error(draft.premiumError, draft)
                Picker("Paid", selection: binding.premiumRecurrence) {
                    ForEach([Recurrence.monthly, .quarterly, .yearly], id: \.self) { Text($0.title).tag($0) }
                }
                if draft.kind == .healthBasic {
                    TextField("Deductible", text: binding.deductibleText, prompt: Text("300 to 2'500"))
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .help("The Franchise: what you pay yourself each year before the insurer pays.")
                }
                Toggle("Add the Premium to Expenses", isOn: binding.addPremium)
                if draft.addPremium {
                    DatePicker("First Payment", selection: binding.premiumStart, displayedComponents: .date)
                }
            }
            Section {
                Toggle("Current Term Ends On", isOn: binding.hasTermEnd)
                if draft.hasTermEnd {
                    DatePicker("Term Ends", selection: binding.termEnd, displayedComponents: .date)
                    Stepper(value: binding.noticeMonths, in: 0...12) {
                        LabeledContent("Notice Period", value: String(localized: "\(draft.noticeMonths) months"))
                    }
                    Toggle("Renews Every Year", isOn: binding.renews)
                }
            } header: {
                Text("Cancelling")
            } footer: {
                VStack(alignment: .leading, spacing: Space.xs) {
                    if let line = draft.cancelByLine {
                        Text(line).font(.callout.weight(.medium)).foregroundStyle(.primary)
                    }
                    GuideNote("Basic health insurance: by 30 November for 1 January. A guide, not advice.")
                }
            }
            Section {
                DisclosureGroup("More Details", isExpanded: binding.moreOpen) {
                    TextField("Policy Number", text: binding.policyNumber)
                    TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            Section {
                HStack {
                    if draft.editing != nil {
                        Button("Delete", role: .destructive) {
                            if let policy = model.policy(draft.editing) { model.delete([policy]) }
                        }
                    }
                    Spacer()
                    Button("Cancel") { model.insuranceForm = nil }
                        .keyboardShortcut(.cancelAction)
                    Button(draft.editing == nil ? "Add" : "Save") { model.saveInsuranceForm() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { insurerFocused = true }
        // A new type brings its usual notice period and how often it's paid.
        .onChange(of: draft.kind) { _, kind in
            guard draft.editing == nil else { return }
            model.insuranceForm?.noticeMonths = kind.defaultNoticeMonths
            model.insuranceForm?.premiumRecurrence = kind.isHealth ? .monthly : .yearly
        }
    }

    @ViewBuilder
    private func error(_ text: String?, _ draft: InsuranceDraft) -> some View {
        if draft.showErrors, let text {
            Text(text).font(.callout).foregroundStyle(Tone.negative)
        }
    }
}
