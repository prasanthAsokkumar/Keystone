import SwiftData
import SwiftUI
import KeystoneKit

/// What the window shows while nobody is signed in (S-071): pick your name and type your code, or open it as the
/// Mac's owner with Touch ID.
struct SignInView: View {
    @Environment(AppModel.self) private var model
    @State private var chosen: PersistentIdentifier?
    @State private var code = ""
    @State private var problem: String?
    @State private var isChecking = false
    @FocusState private var codeFocused: Bool

    var body: some View {
        let _ = model.dataVersion
        let people = model.codeHolders
        VStack(spacing: Space.xl) {
            VStack(spacing: Space.sm) {
                Image(systemName: "person.badge.key").font(.largeTitle).foregroundStyle(.secondary)
                Text("Sign In to Keystone").font(.title2.weight(.semibold))
            }
            if !people.isEmpty {
                VStack(spacing: Space.md) {
                    Picker("Who Are You?", selection: $chosen) {
                        Text("Choose Your Name").tag(PersistentIdentifier?.none)
                        ForEach(people) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                    }
                    .labelsHidden()
                    SecureField("Code", text: $code, prompt: Text("Your code"))
                        .textFieldStyle(.roundedBorder)
                        .focused($codeFocused)
                        .onSubmit(signIn)
                        .disabled(chosen == nil)
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(Tone.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button("Sign In", action: signIn)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(chosen == nil || code.isEmpty || isChecking)
                }
                .frame(width: Layout.signInWidth)
                Divider().frame(width: Layout.signInWidth)
            }
            VStack(spacing: Space.sm) {
                Button(model.authenticator.usesTouchID ? "Open as Admin with Touch ID" : "Open as Admin") {
                    Task { await model.unlock() }
                }
                .disabled(model.isUnlocking)
                Text("Touch ID or the password of this Mac opens everything.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .onChange(of: chosen) {
            code = ""
            problem = nil
            codeFocused = chosen != nil
        }
    }

    private func signIn() {
        guard !isChecking, !code.isEmpty, let member = model.member(chosen) else { return }
        isChecking = true
        let typed = code
        code = ""
        Task {
            defer { isChecking = false }
            switch await model.signIn(member, code: typed) {
            case .open: problem = nil
            case .wrong: problem = String(localized: "That code isn’t right.")
            case .wait(let until):
                problem = String(localized: "Too many wrong codes. Try again at \(until.formatted(date: .omitted, time: .standard)).")
            }
            codeFocused = true
        }
    }
}
