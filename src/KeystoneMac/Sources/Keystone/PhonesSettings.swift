import CoreImage.CIFilterBuiltins
import SwiftData
import SwiftUI
import KeystoneKit

/// The phones in Settings ▸ People & Phones (S-072): who has one, when it last synced, and pairing a new one.
struct PhonesSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var phones: [PhoneDevice]
    @Query(sort: \Member.createdAt) private var members: [Member]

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
            LabeledContent("Add a Phone") {
                Menu("Show Code for") {
                    Button("Owner of This Mac") { model.pairPhone(for: nil) }
                    Divider()
                    ForEach(members) { member in Button(member.name) { model.pairPhone(for: member) } }
                }
                .fixedSize()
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
        .sheet(item: Binding { model.phonePairing } set: { if $0 == nil { model.endPairing() } }) { PairingSheet(pairing: $0) }
    }

    private func owner(of phone: PhoneDevice) -> String {
        phone.isOwners ? String(localized: "Owner of This Mac") : model.scope(of: phone)?.name ?? ""
    }
}

/// The code to scan with the phone, until it has paired or five minutes are over.
struct PairingSheet: View {
    @Environment(AppModel.self) private var model
    let pairing: PhonePairing

    var body: some View {
        VStack(spacing: Space.lg) {
            if let name = pairing.paired {
                Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(Tone.income)
                Text("“\(name)” is paired").font(.title3.weight(.semibold))
            } else {
                Text("Pair a Phone: \(model.member(pairing.person)?.name ?? String(localized: "Owner of This Mac"))").font(.title3.weight(.semibold))
                TimelineView(.periodic(from: .now, by: 1)) { time in
                    let left = pairing.until.timeIntervalSince(time.date)
                    if left > 0 {
                        VStack(spacing: Space.md) {
                            if let image = Self.qrCode(pairing.code.text) {
                                Image(decorative: image, scale: 1)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: Layout.qrCodeSize, height: Layout.qrCodeSize)
                                    .accessibilityLabel("Pairing code")
                            }
                            Text("Good for \(Duration.seconds(left).formatted(.time(pattern: .minuteSecond))) and one phone")
                                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                        }
                    } else {
                        Text("This code has run out. Show a new one.").foregroundStyle(Tone.warning)
                    }
                }
                Text("Open Keystone on the phone, on the same Wi-Fi, and scan this code. Show it to nobody else.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if pairing.paired == nil {
                    Button("Copy Code") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(pairing.code.text, forType: .string)
                    }
                    .help("To paste into the phone if its camera can’t scan")
                }
                Spacer()
                Button(pairing.paired == nil ? "Cancel" : "Done") { model.endPairing() }
                    .keyboardShortcut(pairing.paired == nil ? .cancelAction : .defaultAction)
            }
        }
        .padding(Space.xl)
        .frame(width: Layout.codeSheetWidth)
        .noInitialFocus()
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
