import CoreImage.CIFilterBuiltins
import SwiftData
import SwiftUI
import KeystoneKit

/// The phones in Settings ▸ People & Phones (S-072): who has one, when it last synced, and pairing a new one.
struct PhonesSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var phones: [PhoneDevice]

    var body: some View {
        Section {
            ForEach(phones.filter { !$0.removed }.sorted { $0.createdAt < $1.createdAt }) { phone in
                LabeledContent {
                    Button("Remove") { model.remove(phone) }
                        .help("This phone gets nothing more, and deletes what it has the next time it reaches this Mac")
                } label: {
                    Text(verbatim: [phone.name, owner(of: phone)].joined(separator: " · "))
                    if let last = phone.lastSync { Text("Last synced \(last.formatted(date: .abbreviated, time: .shortened))") }
                }
            }
            LabeledContent("Sign In on a Phone") {
                Button("Show QR Code…") { model.signInOnPhone(in: .settings) }
            }
            if let problem = model.phoneProblem {
                Label("Phones can’t connect: \(problem)", systemImage: "exclamationmark.triangle").foregroundStyle(Tone.warning)
            }
        } header: {
            Text("Phones")
        } footer: {
            Text("Keystone on an iPhone or Android phone syncs with this Mac over your Wi-Fi while Keystone is open here, encrypted and without a cloud. An admin’s phone gets everything, a member’s only the things with their name.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .sheet(item: model.phoneSheet(in: .settings)) { _ in SignInPhoneSheet() }
    }

    private func owner(of phone: PhoneDevice) -> String {
        phone.isOwners ? String(localized: "Owner of This Mac") : model.scope(of: phone)?.name ?? ""
    }
}

extension AppModel {
    /// The sheet in the window or in Settings, never in both. Closing it ends the code.
    func phoneSheet(in place: PhoneSignInPlace) -> Binding<PhoneSignInPlace?> {
        Binding { self.phoneSignIn == place ? place : nil } set: { if $0 == nil { self.endPairing() } }
    }
}

/// Sign In on a Phone: whose phone it is, then the QR code to scan, until the phone is in or five minutes are over.
struct SignInPhoneSheet: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]

    var body: some View {
        VStack(spacing: Space.lg) {
            if let pairing = model.phonePairing {
                if let name = pairing.paired {
                    Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(Tone.income)
                    Text("“\(name)” is signed in").font(.title3.weight(.semibold))
                } else { code(pairing) }
            } else { people }
            HStack {
                if let pairing = model.phonePairing, pairing.paired == nil {
                    Button("Copy Code") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(pairing.code.text, forType: .string)
                    }
                    .help("To paste into the phone if its camera can’t scan")
                }
                Spacer()
                Button(model.phonePairing?.paired == nil ? "Cancel" : "Done") { model.endPairing() }
                    .keyboardShortcut(model.phonePairing?.paired == nil ? .cancelAction : .defaultAction)
            }
        }
        .padding(Space.xl)
        .frame(width: Layout.codeSheetWidth)
        .noInitialFocus()
    }

    /// No one is chosen to begin with: the owner's code opens everything.
    private var people: some View {
        VStack(spacing: Space.md) {
            Text("Whose Phone Is It?").font(.title3.weight(.semibold))
            VStack(spacing: Space.sm) {
                person(String(localized: "Owner of This Mac"), seesAll: true) { model.pairPhone(for: nil) }
                ForEach(members) { member in
                    person(member.name, seesAll: member.accessRole == .admin) { model.pairPhone(for: member) }
                }
            }
        }
    }

    private func person(_ name: String, seesAll: Bool, show: @escaping () -> Void) -> some View {
        Button(action: show) {
            HStack {
                Text(name)
                Spacer()
                Text(seesAll ? "Sees everything" : "Sees their own things").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
    }

    @ViewBuilder
    private func code(_ pairing: PhonePairing) -> some View {
        Text("Sign In on a Phone: \(model.member(pairing.person)?.name ?? String(localized: "Owner of This Mac"))").font(.title3.weight(.semibold))
        TimelineView(.periodic(from: .now, by: 1)) { time in
            let left = pairing.until.timeIntervalSince(time.date)
            if left > 0 {
                VStack(spacing: Space.md) {
                    if let image = Self.qrCode(pairing.code.text) {
                        Image(decorative: image, scale: 1)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: Layout.qrCodeSize, height: Layout.qrCodeSize)
                            .accessibilityLabel("QR code to sign in")
                    }
                    Text("Good for \(Duration.seconds(left).formatted(.time(pattern: .minuteSecond))) and one phone")
                        .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
            } else {
                VStack(spacing: Space.md) {
                    Text("This code has run out.").foregroundStyle(Tone.warning)
                    Button("Show a New Code") { model.pairPhone(for: model.member(pairing.person)) }
                }
            }
        }
        Text("Open Keystone on the phone, on the same Wi-Fi, tap Scan QR Code, and point it here. Show the code to nobody else.")
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    static func qrCode(_ text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        // White around it: scanners need a quiet zone, in dark mode too.
        let framed = output.composited(over: CIImage(color: .white).cropped(to: output.extent.insetBy(dx: -3, dy: -3)))
        return CIContext().createCGImage(framed, from: framed.extent)
    }
}
