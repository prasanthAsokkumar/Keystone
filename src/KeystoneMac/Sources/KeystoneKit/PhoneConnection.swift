import Foundation
import Network

/// One connection between a phone and the Mac: whole frames over TCP, sealed once both sides said hello.
public final class PhoneConnection: @unchecked Sendable {
    private let connection: NWConnection
    private let queue = DispatchQueue(label: "keystone.phone")
    private var channel: SealedChannel?

    init(_ connection: NWConnection) { self.connection = connection }

    /// Connects to a Mac found on the Wi-Fi by its service name. Gives up after `timeout` (away from home, the Mac asleep).
    public static func connect(service: String, timeout: TimeInterval = 10) async throws -> PhoneConnection {
        let endpoint = NWEndpoint.service(name: service, type: PhoneLink.serviceType, domain: "local", interface: nil)
        let parameters = NWParameters.tcp
        parameters.prohibitedInterfaceTypes = [.cellular]
        let link = PhoneConnection(NWConnection(to: endpoint, using: parameters))
        try await link.start(timeout: timeout)
        return link
    }

    func start(timeout: TimeInterval) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            // Both run on `queue`, so only the first answer counts.
            let once = Once(continuation)
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: once.resume(nil)
                case .failed(let error): once.resume(error)
                case .cancelled: once.resume(PhoneLink.Failure.closed)
                default: break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) { [connection] in
                if once.resume(PhoneLink.Failure.timedOut) { connection.cancel() }
            }
        }
    }

    private final class Once: @unchecked Sendable {
        private var continuation: CheckedContinuation<Void, Error>?
        init(_ continuation: CheckedContinuation<Void, Error>) { self.continuation = continuation }
        @discardableResult func resume(_ error: Error?) -> Bool {
            guard let continuation else { return false }
            self.continuation = nil
            if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            return true
        }
    }

    /// Ends the connection if it is still open after this long, so a silent caller doesn't hold it.
    func close(after seconds: TimeInterval) { queue.asyncAfter(deadline: .now() + seconds) { [weak self] in self?.close() } }

    public func close() { connection.cancel() }

    func sendFrame(_ data: Data) async throws {
        guard data.count <= PhoneLink.maxFrame else { throw PhoneLink.Failure.tooLarge }
        let frame = withUnsafeBytes(of: UInt32(data.count).bigEndian) { Data($0) } + data
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: frame, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }

    func receiveFrame(limit: Int) async throws -> Data {
        let length = try await receive(4).reduce(0) { $0 << 8 | Int($1) }
        guard length > 0 else { throw PhoneLink.Failure.badFrame }
        guard length <= limit else { throw PhoneLink.Failure.tooLarge }
        return try await receive(length)
    }

    private func receive(_ count: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
                if let data, data.count == count { continuation.resume(returning: data) } else { continuation.resume(throwing: error ?? PhoneLink.Failure.closed) }
            }
        }
    }

    // MARK: Phone

    /// Says hello as a paired phone, or to pair (nil).
    public func open(phone: UUID?, secret: Data) async throws {
        let opening = PhoneLink.Opening(phone: phone)
        try await sendFrame(opening.frame)
        channel = try await opening.channel(secret: secret, other: receiveFrame(limit: PhoneLink.maxHello), isMac: false)
    }

    /// Asks one thing and waits for the answer.
    public func ask(_ request: PhoneRequest, timeout: TimeInterval = 120) async throws -> PhoneReply {
        close(after: timeout)
        try await send(PhoneCoding.encode(request))
        return try PhoneCoding.decode(PhoneReply.self, from: await receive())
    }

    func send(_ message: Data) async throws {
        guard let sealed = try channel?.seal(message) else { throw PhoneLink.Failure.badHello }
        try await sendFrame(sealed)
    }

    func receive() async throws -> Data {
        let frame = try await receiveFrame(limit: PhoneLink.maxFrame)
        guard let message = try channel?.open(frame) else { throw PhoneLink.Failure.badHello }
        return message
    }

    // MARK: Mac

    /// Answers a phone's hello. `secret` gives the key for its id, or the pairing code's for nil; nil hangs up.
    func accept(secret: @Sendable (UUID?) async -> Data?) async throws -> UUID? {
        let first = try await receiveFrame(limit: PhoneLink.maxHello)
        guard let hello = try? JSONDecoder().decode(PhoneLink.Hello.self, from: first) else { throw PhoneLink.Failure.badHello }
        // Someone unknown gets the same silence whoever they say they are.
        guard let key = await secret(hello.phone) else { throw PhoneLink.Failure.badKey }
        let opening = PhoneLink.Opening()
        channel = try opening.channel(secret: key, other: first, isMac: true)
        try await sendFrame(opening.frame)
        return hello.phone
    }
}

/// The Mac's end: announces itself on the Wi-Fi under a random name and answers phones.
public final class PhoneServer: @unchecked Sendable {
    public typealias Secret = @Sendable (UUID?) async -> Data?
    public typealias Answer = @Sendable (UUID?, PhoneRequest) async -> PhoneReply

    private let listener: NWListener
    private let queue = DispatchQueue(label: "keystone.phone.server")
    private var open = 0
    /// More than a household's phones at once is someone else trying.
    private static let most = 12

    public init(service: String, secret: @escaping Secret, answer: @escaping Answer, failed: @escaping @Sendable (Error) -> Void = { _ in }) throws {
        listener = try NWListener(using: .tcp)
        listener.service = NWListener.Service(name: service, type: PhoneLink.serviceType)
        listener.stateUpdateHandler = { state in
            if case .failed(let error) = state { failed(error) }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self, open < Self.most else { return connection.cancel() }
            open += 1
            Task {
                await Self.serve(PhoneConnection(connection), secret: secret, answer: answer)
                self.queue.async { self.open -= 1 }
            }
        }
        listener.start(queue: queue)
    }

    public func stop() { listener.cancel() }

    private static func serve(_ link: PhoneConnection, secret: Secret, answer: Answer) async {
        defer { link.close() }
        do {
            try await link.start(timeout: 10)
            link.close(after: 300)
            let phone = try await link.accept(secret: secret)
            // A caller without the key fails at the first message, before anything is read or said.
            while true {
                let request = try PhoneCoding.decode(PhoneRequest.self, from: await link.receive())
                try await link.send(PhoneCoding.encode(await answer(phone, request)))
            }
        } catch {}
    }
}
