import SwiftUI
import KeystoneKit

/// Add Account / Edit Account (S-001): a sheet, one short task.
struct AccountSheet: View {
    @Environment(AppModel.self) private var model
    @FocusState private var nameFocused: Bool

    var body: some View {
        if let draft = model.accountSheet {
            let binding = Binding { model.accountSheet ?? draft } set: { model.accountSheet = $0 }
            VStack(spacing: 0) {
                Text(draft.editing == nil ? "Add Account" : "Edit Account")
                    .font(.headline)
                    .padding(.top, Space.xl)
                Form {
                    Section {
                        TextField("Name", text: binding.name, prompt: Text("Household Account"))
                            .focused($nameFocused)
                        if draft.showErrors, let error = draft.nameError { message(error) }
                        Picker("Type", selection: binding.kind) {
                            ForEach(AccountKind.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
                        }
                        TextField("IBAN (optional)", text: binding.iban, prompt: Text("CH93 0076 2011 6238 5295 7"))
                        if let warning = draft.ibanWarning {
                            message(warning, tone: Tone.warning)
                        } else {
                            Text("Used to recognise this account in bank statements.")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Section {
                        TextField("Balance Today", text: binding.balanceText, prompt: Text("0.00"))
                            .multilineTextAlignment(.trailing).monospacedDigit()
                        if draft.showErrors, let error = draft.balanceError { message(error) }
                        TextField("Overdraft Limit (optional)", text: binding.overdraftText, prompt: Text("0.00"))
                            .multilineTextAlignment(.trailing).monospacedDigit()
                        if draft.showErrors, let error = draft.overdraftError { message(error) }
                    } footer: {
                        Text("What the bank shows today. Keystone works out the rest from your entries.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .formStyle(.grouped)
                .fitsContent()
                HStack {
                    Spacer()
                    Button("Cancel") { model.accountSheet = nil }
                        .keyboardShortcut(.cancelAction)
                    Button(draft.editing == nil ? "Add" : "Save") { model.saveAccountSheet() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
                .padding([.horizontal, .bottom], Space.xl)
            }
            .frame(width: Layout.sheetWidth)
            .onAppear { nameFocused = draft.editing == nil }
        }
    }

    private func message(_ text: String, tone: Color = Tone.negative) -> some View {
        Text(text).font(.callout).foregroundStyle(tone)
    }
}
