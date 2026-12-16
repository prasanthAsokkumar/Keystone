import AVFoundation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import VisionKit
import KeystoneKit

/// A letter for the Mac's Inbox: the camera's document scanner, or a file where there is no camera.
struct ScanSheet: View {
    @Environment(PhoneStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var problem = false

    private var hasCamera: Bool {
        VNDocumentCameraViewController.isSupported && AVCaptureDevice.default(for: .video) != nil
            && ![.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video))
    }

    var body: some View {
        if hasCamera {
            DocumentCamera { pages in
                if let pages, let pdf = Self.pdf(pages) { send(pdf, name: "Scan.pdf") } else { dismiss() }
            }
            .ignoresSafeArea()
        } else {
            NavigationStack {
                ContentUnavailableView {
                    Label("No Camera", systemImage: "doc.viewfinder")
                } description: {
                    Text("Choose a PDF or picture instead.")
                } actions: {
                    Button("Choose a File") { picking = true }.buttonStyle(.borderedProminent)
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf, .jpeg, .png, .heic]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) { send(data, name: url.lastPathComponent) }
            }
            .alert("The File Is Too Large", isPresented: $problem) {}
        }
    }

    private func send(_ data: Data, name: String) {
        // base64 makes it a third longer, and it must fit one message.
        guard data.count < PhoneLink.maxFrame / 4 * 3 - 4096 else { problem = true; return }
        store.add(PhoneChange(kind: .scan, fileName: name, file: data))
        dismiss()
    }

    /// One A4-sized page per scan, as JPEG at a size that stays readable for text recognition.
    private static func pdf(_ pages: [UIImage]) -> Data? {
        let document = PDFDocument()
        for image in pages {
            let scale = min(1, 2400 / max(image.size.width, image.size.height))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            guard let jpeg = small.jpegData(compressionQuality: 0.7), let compressed = UIImage(data: jpeg) else { continue }
            let points = CGRect(x: 0, y: 0, width: 595, height: 595 * size.height / size.width)
            let page = PDFPage(image: compressed, options: [.mediaBox: points, .compressionQuality: 0.7])
            if let page { document.insert(page, at: document.pageCount) }
        }
        return document.pageCount > 0 ? document.dataRepresentation() : nil
    }
}

private struct DocumentCamera: UIViewControllerRepresentable {
    /// The pages, or nil when cancelled.
    let done: ([UIImage]?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let done: ([UIImage]?) -> Void
        init(done: @escaping ([UIImage]?) -> Void) { self.done = done }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            done((0..<scan.pageCount).map(scan.imageOfPage))
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { done(nil) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { done(nil) }
    }
}
