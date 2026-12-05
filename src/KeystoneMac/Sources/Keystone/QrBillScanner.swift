import CoreImage
import Foundation
import ImageIO
import KeystoneKit
import PDFKit
import Vision

/// Finds a Swiss QR-bill's code in a PDF (first pages) or a photo, with Vision (S-015).
enum QrBillScanner {
    /// The QR-bill in the file, or nil. Runs off the main thread.
    nonisolated static func read(_ file: URL) async -> QrBill? {
        await Task.detached(priority: .userInitiated) {
            for image in images(of: file) {
                for payload in codes(in: image) {
                    if let bill = QrBill.parse(payload) { return bill }
                }
            }
            return nil
        }.value
    }

    /// A PDF's first three pages, drawn sharp enough for a QR code, or the picture itself.
    nonisolated private static func images(of file: URL) -> [CGImage] {
        if file.pathExtension.lowercased() == "pdf" {
            guard let pdf = PDFDocument(url: file) else { return [] }
            return (0..<min(pdf.pageCount, 3)).compactMap { index in
                guard let page = pdf.page(at: index) else { return nil }
                let bounds = page.bounds(for: .mediaBox)
                let scale = 2000 / max(bounds.width, bounds.height, 1)
                let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
                return page.thumbnail(of: size, for: .mediaBox).cgImage(forProposedRect: nil, context: nil, hints: nil)
            }
        }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return [] }
        return [image]
    }

    nonisolated private static func codes(in image: CGImage) -> [String] {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap(\.payloadStringValue)
    }

    /// A QR code picture of a payload, for the self-test and snapshots.
    nonisolated static func image(of payload: String) -> CGImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let padded = output.composited(over: CIImage(color: .white).cropped(to: output.extent.insetBy(dx: -64, dy: -64)))
        return CIContext().createCGImage(padded, from: padded.extent)
    }
}
