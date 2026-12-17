@preconcurrency import AVFoundation
import SwiftUI
import KeystoneKit

/// Before pairing: what to do on the Mac, and the camera for its code.
struct PairView: View {
    @Environment(PhoneStore.self) private var store
    @State private var scanning = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "macbook.and.iphone").font(.system(size: 64)).foregroundStyle(.tint).padding(.top, 48)
                    Text("Sign In to Keystone").font(.title.bold())
                    VStack(alignment: .leading, spacing: 16) {
                        step(1, "Put this iPhone and the Mac on the same Wi-Fi.")
                        step(2, "On the Mac, open Keystone and choose Window ▸ Sign In on a Phone.")
                        step(3, "Choose your name there, then scan the QR code here.")
                    }
                    if let trouble = store.trouble { TroubleLabel(trouble: trouble, pairing: true) }
                    if store.isSyncing {
                        ProgressView("Signing in…")
                    } else {
                        VStack(spacing: 12) {
                            Button { scanning = true } label: { Label("Scan QR Code", systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity) }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.large)
                            HStack {
                                Text("Camera doesn’t work?").font(.footnote).foregroundStyle(.secondary)
                                PasteButton(payloadType: String.self) { texts in
                                    Task { @MainActor in if let text = texts.first { _ = await store.pair(with: text) } }
                                }
                                .controlSize(.small)
                                .tint(.secondary)
                            }
                        }
                    }
                    Text("Your data goes straight from the Mac to this iPhone, encrypted. There is no cloud.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(24)
            }
        }
        .sheet(isPresented: $scanning) {
            CodeScannerSheet { text in
                scanning = false
                Task { _ = await store.pair(with: text) }
            }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "\(number).circle.fill").foregroundStyle(.tint)
            Text(text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TroubleLabel: View {
    let trouble: PhoneStore.Trouble
    var pairing = false

    var body: some View {
        Label {
            switch trouble {
            case .notFound: Text("Your Mac isn’t there. Is Keystone open on it, and are both on the same Wi-Fi? Allow Local Network for Keystone in the iPhone’s Settings.")
            case .refused:
                if pairing { Text("That code doesn’t work, or has run out. Show a new one on the Mac.") }
                else { Text("The Mac didn’t accept this iPhone. If it goes on, sign out here and in again.") }
            case .notKept: Text("This iPhone couldn’t keep what you added. Is its storage full?")
            case .removed: Text("This iPhone was removed on the Mac. Its data is deleted.")
            }
        } icon: { Image(systemName: "exclamationmark.triangle") }
        .font(.callout)
        .foregroundStyle(.orange)
    }
}

private struct CodeScannerSheet: View {
    let found: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var allowed: Bool?

    var body: some View {
        NavigationStack {
            Group {
                if allowed == true, AVCaptureDevice.default(for: .video) != nil {
                    CodeCamera(found: found).ignoresSafeArea()
                } else if allowed != nil {
                    ContentUnavailableView("No Camera", systemImage: "camera", description: Text("Allow the camera for Keystone in Settings, or use Copy Code on the Mac and paste it here."))
                }
            }
            .navigationTitle("Scan QR Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .task { allowed = await AVCaptureDevice.requestAccess(for: .video) }
    }
}

/// The camera, looking for Keystone's QR code only.
private struct CodeCamera: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> Controller { Controller(found: found) }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        private let found: (String) -> Void
        private nonisolated(unsafe) let session = AVCaptureSession()
        private var preview: AVCaptureVideoPreviewLayer?
        private var isDone = false

        init(found: @escaping (String) -> Void) {
            self.found = found
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidLoad() {
            super.viewDidLoad()
            let output = AVCaptureMetadataOutput()
            guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera),
                  session.canAddInput(input), session.canAddOutput(output) else { return }
            session.addInput(input)
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            view.layer.addSublayer(layer)
            preview = layer
            // Starting blocks until the camera runs.
            DispatchQueue.global().async { [session] in session.startRunning() }
        }

        override func viewDidLayoutSubviews() { preview?.frame = view.bounds }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            DispatchQueue.global().async { [session] in session.stopRunning() }
        }

        nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            let texts = objects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
            MainActor.assumeIsolated {
                guard !isDone, let text = texts.first(where: { PairingCode(text: $0) != nil }) else { return }
                isDone = true
                found(text)
            }
        }
    }
}
