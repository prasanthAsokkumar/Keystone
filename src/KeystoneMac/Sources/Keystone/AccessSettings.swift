import SwiftData
import SwiftUI
import KeystoneKit

/// Settings ▸ Sign-Ins (S-071): whether people sign in, and what each household member may see. Admins only.
struct AccessSettings: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @Query private var settings: [HouseholdSettings]
    @State private var refused = false
    @State private var codeFor: Member?

    var body: some View {
        let on = settings.first?.signInsOn ?? false
        Section {
            Toggle(isOn: Binding(get: { on }, set: { value in Task { refused = !(await model.setSignIns(on: value)) } })) {
                Text("Everyone Signs In")
                Text("Keystone asks who you are when it opens, when the Mac locks or sleeps, and with ⌘L.")
            }
            .disabled(!model.authenticator.isAvailable)
            if refused {
                Label("Sign-ins stay off: Touch ID or your password wasn’t confirmed.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Tone.warning)
            } else if !model.authenticator.isAvailable {
                Label("This Mac has no password or Touch ID to ask for.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Tone.warning)
            }
        } footer: {
            Text("This hides things inside Keystone. The papers in the documents folder and Keystone’s data stay readable to anyone who uses this macOS account, and whoever knows its password can open Keystone as admin.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        Section {
            LabeledContent("Owner of This Mac") {
                Text("Admin, with Touch ID or the Mac’s password").foregroundStyle(.secondary)
            }
            ForEach(members) { member in
                LabeledContent {
                    HStack(spacing: Space.sm) {
                        Picker("Role", selection: Binding { member.accessRole } set: { model.setRole($0, of: member) }) {
                            Text("No Sign-In").tag(AccessRole.none)
                            Text("Member").tag(AccessRole.member)
                            Text("Admin").tag(AccessRole.admin)
                        }
                        .labelsHidden()
                        .fixedSize()
                        Button(member.codeHash.isEmpty ? "Set Code…" : "Change Code…") { codeFor = member }
                            .disabled(member.accessRole == .none)
                    }
                } label: {
                    Text(member.name)
                    if member.accessRole != .none, member.codeHash.isEmpty {
                        Text("Needs a code to sign in")
                    }
                }
            }
        } header: {
            Text("People")
        } footer: {
            Text("Members see and change only the things with their name. Shared things, accounts, totals, net worth, planning, taxes, notes, imports, exports and settings are for admins.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .sheet(item: $codeFor) { CodeSheet(member: $0) }
        PhonesSettings()
    }
}

/// A new code, typed twice.
private struct CodeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let member: Member
    @State private var code = ""
    @State private var again = ""
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                SecureField("New Code", text: $code)
                SecureField("Again", text: $again)
                if let problem {
                    Text(problem).font(.callout).foregroundStyle(Tone.negative)
                }
            } header: {
                Text("Code for \(member.name)")
            } footer: {
                Text("At least \(AccessCode.minimumLength) characters. Keystone can’t show it later, but an admin can set a new one.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Set Code", action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: Layout.codeSheetWidth)
        .noInitialFocus()
    }

    private func save() {
        if code != again {
            problem = String(localized: "The two codes are not the same.")
        } else if !model.setCode(code, of: member) {
            problem = String(localized: "Use at least \(AccessCode.minimumLength) characters.")
        } else {
            dismiss()
        }
    }
}
