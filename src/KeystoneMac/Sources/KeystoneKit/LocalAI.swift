import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// A paper as the model sees it: its text, or for a scan without text a picture of its first page.
public struct AIDocument: Sendable, Equatable {
    public var fileName: String
    public var text: String
    /// PNG, at most 1280 px on the long side.
    public var image: Data?

    public init(fileName: String, text: String, image: Data? = nil) {
        self.fileName = fileName
        self.text = text
        self.image = image
    }

    public var isImage: Bool { image != nil }

    /// Reads a file: PDFs and text files by their text; scans and photos as a picture, which the vision model reads
    /// better than recognised text. Slow: call it off the main thread.
    public static func read(_ file: URL) -> AIDocument {
        let name = file.lastPathComponent
        let ext = file.pathExtension.lowercased()
        if ext == "pdf", let pdf = PDFDocument(url: file) {
            let text = pdf.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if text.count >= 20 { return AIDocument(fileName: name, text: String(text.prefix(60_000))) }
            return AIDocument(fileName: name, text: "", image: pdf.page(at: 0).flatMap(DocumentText.render).flatMap(png))
        }
        if ["txt", "md", "csv"].contains(ext) {
            return AIDocument(fileName: name, text: String(((try? String(contentsOf: file, encoding: .utf8)) ?? "").prefix(60_000)))
        }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return AIDocument(fileName: name, text: "") }
        return AIDocument(fileName: name, text: "", image: png(image))
    }

    /// Scales a picture down to 1280 px and encodes it as PNG.
    static func png(_ image: CGImage) -> Data? {
        let scale = min(1, 1280 / CGFloat(max(image.width, image.height, 1)))
        let width = Int(CGFloat(image.width) * scale), height = Int(CGFloat(image.height) * scale)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let scaled = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, scaled, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// The context the model reserves. Memory grows with it, so it is sized to the paper: instructions, text, answer.
    public var contextSize: Int {
        let documentTokens = isImage ? 2_100 : text.count / 3
        // A statement's answer lists every booking, so it can be nearly as long as the text.
        let answerTokens = isImage ? 1_500 : max(1_500, documentTokens)
        let needed = documentTokens + answerTokens + 1_000
        var size = 4_096
        while size < needed && size < 32_768 { size *= 2 }
        return size
    }
}

/// Why the local AI gave no answer, in words a person can act on (the app translates them).
public enum AIError: Error, Equatable, Sendable {
    case unreachable(endpoint: String)
    case modelMissing(String)
    case tooSlow
    case unreadableAnswer
    case server(String)
}

/// A model that answers a question about a paper with JSON in a given format. Ollama on this Mac in the app; a fake
/// in tests and the self-test.
public protocol AIModel: Sendable {
    func answer(instructions: String, document: AIDocument, request: String, schema: [String: JSONValue]) async throws -> String
}

/// Ollama's chat API at `endpoint` (http://localhost:11434), so papers never leave the Mac.
public struct Ollama: AIModel {
    public var endpoint: URL
    public var model: String
    /// Keeps the model loaded between papers, so only the first one waits for it.
    static let keepAlive = "30m"

    public init(endpoint: URL, model: String) {
        self.endpoint = endpoint
        self.model = model
    }

    /// The models installed in Ollama.
    public func models() async throws -> [String] {
        let data = try await send(URLRequest(url: endpoint.appending(path: "api/tags"), timeoutInterval: 5))
        guard case .object(let root)? = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .array(let models)? = root["models"] else { return [] }
        return models.compactMap { if case .object(let model) = $0, case .string(let name)? = model["name"] { name } else { nil } }
    }

    public func answer(instructions: String, document: AIDocument, request: String, schema: [String: JSONValue]) async throws -> String {
        var user: [String: JSONValue] = [
            "role": "user",
            "content": .string(document.isImage ? "The attached image is \"\(document.fileName)\". \(request)"
                                                : "Document \"\(document.fileName)\":\n\n\(document.text)"),
        ]
        if let image = document.image { user["images"] = .array([.string(image.base64EncodedString())]) }
        let body: JSONValue = .object([
            "model": .string(model),
            "stream": .bool(false),
            "format": .object(schema),
            "keep_alive": .string(Self.keepAlive),
            "options": .object(["temperature": .number(0), "num_ctx": .number(Double(document.contextSize))]),
            "messages": .array([.object(["role": "system", "content": .string(instructions)]), .object(user)]),
        ])
        // Local models take a while on long papers, the first one most, while the model loads.
        var request = URLRequest(url: endpoint.appending(path: "api/chat"), timeoutInterval: 600)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let data = try await send(request)
        guard case .object(let root)? = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .object(let message)? = root["message"], case .string(let content)? = message["content"] else {
            throw AIError.unreadableAnswer
        }
        return content
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where error.code == .timedOut {
            throw AIError.tooSlow
        } catch {
            throw AIError.unreachable(endpoint: endpoint.absoluteString)
        }
        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return data }
        var message = "Ollama answered \(http.statusCode)."
        if case .object(let root)? = try? JSONDecoder().decode(JSONValue.self, from: data), case .string(let error)? = root["error"] {
            message = error
        }
        if message.localizedCaseInsensitiveContains("not found") { throw AIError.modelMissing(model) }
        throw AIError.server(message)
    }
}

/// JSON as plain values, Sendable, for answer formats and Ollama's replies.
public enum JSONValue: Codable, Equatable, Sendable {
    case string(String), number(Double), bool(Bool), array([JSONValue]), object([String: JSONValue]), null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

extension JSONValue: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) { self = .string(value) }
}
