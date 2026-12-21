import Foundation
import KeystoneKit
import UIKit

/// The phone's copy of the Mac's data and what waits to be sent.
@Observable
final class PhoneStore {
    /// This phone on its Mac. The key is in the keychain.
    struct Pairing: Codable { var phone: UUID; var service: String }

    /// The sheet on show; an appointment or shopping item is the one to change, or nil for a new one.
    enum Adding: Identifiable {
        case expense, task, scan, settings, appointment(PhoneSnapshot.Meeting?), shopping(PhoneSnapshot.Wish?)
        var id: String {
            switch self {
            case .expense: "expense"
            case .task: "task"
            case .scan: "scan"
            case .settings: "settings"
            case .appointment(let meeting): "appointment \(meeting?.id ?? "")"
            case .shopping(let wish): "shopping \(wish?.id ?? "")"
            }
        }
    }
    enum Trouble: Equatable { case notFound, refused, removed, notKept }

    private(set) var pairing: Pairing?
    private(set) var synced: PhoneSnapshot?
    /// Done here, not yet on the Mac. A scan's file is kept apart, under `scans/`.
    private(set) var waiting: [PhoneChange] = []
    private(set) var isSyncing = false
    private(set) var trouble: Trouble?
    private var syncAgain = false

    var tab = PhoneTab.today
    /// The Documents tab shows the contracts.
    var showsContracts = false
    var adding: Adding?

    var isPaired: Bool { pairing != nil }
    /// What to show: the Mac's data with the waiting changes already in it.
    var data: PhoneSnapshot { (synced ?? PhoneSnapshot(madeAt: .distantPast, person: "", isAdmin: false)).applying(waiting) }

    init() { load() }

    private func load() {
        pairing = Vault.read("pairing.json").flatMap { try? PhoneCoding.decode(Pairing.self, from: $0) }
        // The keychain outlives the app: without the app's own files this is a new installation.
        // (Started while the iPhone is locked, the file is there but can't be read: then the key stays.)
        if pairing == nil, !Vault.exists("pairing.json") { Vault.key = nil }
        synced = Vault.read("data.json").flatMap { try? PhoneCoding.decode(PhoneSnapshot.self, from: $0) }
        waiting = Vault.read("waiting.json").flatMap { try? PhoneCoding.decode([PhoneChange].self, from: $0) } ?? []
    }

    /// Again once the iPhone is unlocked, if the files couldn't be read at the start.
    func loadIfNeeded() { if pairing == nil, Vault.exists("pairing.json") { load() } }

    private func saveWaiting() { try? Vault.write(PhoneCoding.encode(waiting), to: "waiting.json") }

    private func keep(_ snapshot: PhoneSnapshot) {
        synced = snapshot
        try? Vault.write(PhoneCoding.encode(snapshot), to: "data.json")
        // Opened papers stay for later, until the Mac no longer gives this phone the document.
        let known = Set(snapshot.documents.map(\.id))
        for id in Vault.names(in: "papers") where !known.contains(id) { Vault.remove("papers/\(id)") }
    }

    // MARK: Pairing

    func pair(with text: String) async -> Bool {
        guard let code = PairingCode(text: text) else { trouble = .refused; return false }
        trouble = nil
        isSyncing = true
        defer { isSyncing = false }
        do {
            let link = try await PhoneConnection.connect(service: code.service)
            defer { link.close() }
            do {
                try await link.open(phone: nil, secret: code.secret)
                let reply = try await link.ask(PhoneRequest(kind: .pair, name: UIDevice.current.name))
                guard let phone = reply.phone, let key = reply.key, key.count == 32, let snapshot = reply.snapshot else { trouble = .refused; return false }
                let new = Pairing(phone: phone, service: code.service)
                try Vault.write(PhoneCoding.encode(new), to: "pairing.json")
                Vault.key = key
                keep(snapshot)
                pairing = new
                return true
            } catch { trouble = .refused }
        } catch { trouble = .notFound }
        return false
    }

    /// Forgets the Mac and deletes everything from this phone.
    func unpair(because trouble: Trouble? = nil) {
        Vault.wipe()
        pairing = nil
        synced = nil
        waiting = []
        adding = nil
        tab = .today
        showsContracts = false
        self.trouble = trouble
    }

    // MARK: Syncing

    func sync() async {
        guard let pairing, let key = Vault.key else { return }
        // Something added meanwhile goes in another round.
        guard !isSyncing else { syncAgain = true; return }
        isSyncing = true
        defer {
            isSyncing = false
            if syncAgain, trouble == nil { syncAgain = false; Task { await sync() } }
        }
        do {
            let link = try await PhoneConnection.connect(service: pairing.service)
            defer { link.close() }
            do {
                try await link.open(phone: pairing.phone, secret: key)
                // Scans go one at a time, each after the last arrived; the rest together, last, with the fresh data.
                for scan in waiting where scan.kind == .scan {
                    var whole = scan
                    whole.file = Vault.read("scans/\(scan.id)")
                    guard try await send([whole], on: link) else { return }
                }
                guard try await send(waiting.filter { $0.kind != .scan }, on: link) else { return }
                trouble = nil
            } catch { trouble = .refused }
        } catch { trouble = .notFound }
    }

    private func send(_ changes: [PhoneChange], on link: PhoneConnection) async throws -> Bool {
        let reply = try await link.ask(PhoneRequest(kind: .sync, changes: changes))
        if reply.problem == .removed {
            unpair(because: .removed)
            return false
        }
        guard isPaired, let snapshot = reply.snapshot else { throw PhoneLink.Failure.closed }
        let done = Set(reply.done ?? [])
        for change in waiting where change.kind == .scan && done.contains(change.id) { Vault.remove("scans/\(change.id)") }
        waiting.removeAll { done.contains($0.id) }
        saveWaiting()
        keep(snapshot)
        return true
    }

    /// Keeps a change and sends it when the Mac is there.
    func add(_ change: PhoneChange) {
        var change = change
        if let file = change.file {
            do { try Vault.write(file, to: "scans/\(change.id)") } catch { trouble = .notKept; return }
            change.file = nil
        }
        waiting.append(change)
        saveWaiting()
        Task { await sync() }
    }

    // MARK: Papers

    /// The document's file: the copy kept here, else from the Mac.
    func file(of paper: PhoneSnapshot.Paper) async throws -> URL {
        let folder = "papers/\(paper.id)"
        if let name = Vault.names(in: folder).first { return Vault.url("\(folder)/\(name)") }
        guard let pairing, let key = Vault.key else { throw PhoneLink.Failure.closed }
        let link = try await PhoneConnection.connect(service: pairing.service)
        defer { link.close() }
        try await link.open(phone: pairing.phone, secret: key)
        let reply = try await link.ask(PhoneRequest(kind: .file, document: paper.id))
        guard let data = reply.file, let name = reply.fileName.map({ ($0 as NSString).lastPathComponent }), !name.isEmpty else { throw FileProblem(reply.problem) }
        try Vault.write(data, to: "\(folder)/\(name)")
        return Vault.url("\(folder)/\(name)")
    }

    struct FileProblem: Error {
        let problem: PhoneReply.Problem?
        init(_ problem: PhoneReply.Problem?) { self.problem = problem }
    }

    /// The simulator has no camera: `SIMCTL_CHILD_KEYSTONE_PAIR=<code>` pairs at launch. Not in a released app.
    func testingPair() async {
        #if DEBUG
        if !isPaired, let code = ProcessInfo.processInfo.environment["KEYSTONE_PAIR"] { _ = await pair(with: code) }
        #endif
    }
}
