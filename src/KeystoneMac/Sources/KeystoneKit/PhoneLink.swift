import CryptoKit
import Foundation

/// How a phone and the Mac talk (S-072, docs/PHONE-SYNC.md): a P-256 key exchange bound to a secret both already have,
/// then AES-GCM with a counter each way. Only standard parts, so an Android app can speak it too.
/// The secret is the pairing code's (once, for five minutes) or the phone's own key, which the Mac gives it when pairing.
public enum PhoneLink {
    public static let version = 1
    public static let serviceType = "_keystone._tcp"
    /// A frame is a 4-byte length and that many bytes. Before both sides are proven, only small ones are read.
    public static let maxHello = 1024
    public static let maxFrame = 64 * 1024 * 1024

    public enum Failure: Error, Equatable { case badHello, badKey, badFrame, tooLarge, closed, timedOut }

    /// The first frame of each side, in the clear: who is calling (a phone's id, or nil to pair) and a fresh public key.
    public struct Hello: Codable, Equatable, Sendable {
        public var version: Int
        public var phone: UUID?
        public var key: Data
    }

    /// One side's fresh key and what it sends first.
    public struct Opening: Sendable {
        let ephemeral = P256.KeyAgreement.PrivateKey()
        public let frame: Data

        public init(phone: UUID? = nil) {
            let hello = Hello(version: PhoneLink.version, phone: phone, key: ephemeral.publicKey.x963Representation)
            frame = (try? JSONEncoder().encode(hello)) ?? Data()
        }

        /// The sealed channel, once the other side's first frame is here. Both first frames go into the keys, so neither
        /// can be swapped on the way. A wrong secret shows at the first message: it doesn't open.
        public func channel(secret: Data, other: Data, isMac: Bool) throws -> SealedChannel {
            guard secret.count == 32, let hello = try? JSONDecoder().decode(Hello.self, from: other), hello.version == PhoneLink.version,
                  let key = try? P256.KeyAgreement.PublicKey(x963Representation: hello.key),
                  let shared = try? ephemeral.sharedSecretFromKeyAgreement(with: key) else { throw Failure.badHello }
            let phoneFrame = isMac ? other : frame, macFrame = isMac ? frame : other
            let info = Data("keystone-phone-1".utf8) + Data(SHA256.hash(data: phoneFrame)) + Data(SHA256.hash(data: macFrame))
            let keys = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: secret, sharedInfo: info, outputByteCount: 64)
                .withUnsafeBytes { Data($0) }
            let fromPhone = SymmetricKey(data: keys.prefix(32)), fromMac = SymmetricKey(data: keys.suffix(32))
            return SealedChannel(sending: isMac ? fromMac : fromPhone, receiving: isMac ? fromPhone : fromMac)
        }
    }

    public static func newSecret() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
}

/// Seals and opens messages in order: one repeated, dropped, changed or out of turn doesn't open.
public struct SealedChannel: Sendable {
    private let sending: SymmetricKey
    private let receiving: SymmetricKey
    private var sent: UInt64 = 0
    private var received: UInt64 = 0

    init(sending: SymmetricKey, receiving: SymmetricKey) {
        self.sending = sending
        self.receiving = receiving
    }

    /// Four zero bytes and the message's number, big-endian. Keys are fresh for each connection, so none repeats.
    private static func nonce(_ count: UInt64) throws -> AES.GCM.Nonce {
        try AES.GCM.Nonce(data: Data(count: 4) + withUnsafeBytes(of: count.bigEndian) { Data($0) })
    }

    /// The ciphertext followed by its 16-byte tag.
    public mutating func seal(_ message: Data) throws -> Data {
        let box = try AES.GCM.seal(message, using: sending, nonce: Self.nonce(sent))
        sent += 1
        // A fresh copy: CryptoKit's parts are slices that don't start at 0.
        return Data([UInt8](box.ciphertext) + [UInt8](box.tag))
    }

    public mutating func open(_ frame: Data) throws -> Data {
        guard frame.count >= 16,
              let box = try? AES.GCM.SealedBox(nonce: Self.nonce(received), ciphertext: frame.dropLast(16), tag: frame.suffix(16)),
              let message = try? AES.GCM.open(box, using: receiving) else { throw PhoneLink.Failure.badKey }
        received += 1
        return message
    }
}

/// What the Mac shows as a QR code to pair one phone: where to find it on the Wi-Fi and a secret for this one time.
public struct PairingCode: Equatable, Sendable {
    public static let lifetime: TimeInterval = 300
    public let service: String
    public let secret: Data

    public init(service: String, secret: Data = PhoneLink.newSecret()) {
        self.service = service
        self.secret = secret
    }

    public var text: String {
        let code = secret.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "keystone1:\(service):\(code)"
    }

    public init?(text: String) {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":").map(String.init)
        guard parts.count == 3, parts[0] == "keystone1", !parts[1].isEmpty,
              let secret = Data(base64Encoded: parts[2].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/") + "="),
              secret.count == 32 else { return nil }
        self.init(service: parts[1], secret: secret)
    }
}
