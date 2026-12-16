import Foundation
import Testing
@testable import KeystoneKit

struct PhoneTests {
    private func channels(_ phoneSecret: Data, _ macSecret: Data) throws -> (phone: SealedChannel, mac: SealedChannel) {
        let phone = PhoneLink.Opening(phone: UUID()), mac = PhoneLink.Opening()
        return (try phone.channel(secret: phoneSecret, other: mac.frame, isMac: false), try mac.channel(secret: macSecret, other: phone.frame, isMac: true))
    }

    @Test func bothSidesUnderstandEachOther() throws {
        let secret = PhoneLink.newSecret()
        var (phone, mac) = try channels(secret, secret)
        for text in ["one", "two", ""] {
            #expect(try mac.open(phone.seal(Data(text.utf8))) == Data(text.utf8))
            #expect(try phone.open(mac.seal(Data(text.utf8))) == Data(text.utf8))
        }
    }

    @Test func aWrongKeyOpensNothing() throws {
        var (phone, mac) = try channels(PhoneLink.newSecret(), PhoneLink.newSecret())
        let sealed = try phone.seal(Data("secret".utf8))
        #expect(throws: PhoneLink.Failure.badKey) { try mac.open(sealed) }
    }

    @Test func changedRepeatedAndReturnedMessagesDontOpen() throws {
        let secret = PhoneLink.newSecret()
        var (phone, mac) = try channels(secret, secret)
        let first = try phone.seal(Data("pay once".utf8))
        var changed = first
        changed[0] ^= 1
        #expect(throws: PhoneLink.Failure.badKey) { try mac.open(changed) }
        #expect(throws: PhoneLink.Failure.badKey, "a message sent back to its sender") { try phone.open(first) }
        _ = try mac.open(first)
        #expect(throws: PhoneLink.Failure.badKey, "the same message again") { try mac.open(first) }
    }

    @Test func aSwappedHelloIsNoticed() throws {
        let secret = PhoneLink.newSecret()
        let phone = PhoneLink.Opening(), mac = PhoneLink.Opening(), between = PhoneLink.Opening()
        var a = try phone.channel(secret: secret, other: between.frame, isMac: false)
        var b = try mac.channel(secret: secret, other: between.frame, isMac: true)
        let sealed = try a.seal(Data("x".utf8))
        #expect(throws: PhoneLink.Failure.badKey) { try b.open(sealed) }
    }

    @Test func pairingCodesSurviveTheQRCode() {
        for _ in 0..<50 {
            let code = PairingCode(service: "Keystone-1a2b")
            #expect(PairingCode(text: code.text) == code)
        }
        #expect(PairingCode(text: "https://example.ch") == nil)
        #expect(PairingCode(text: "keystone1:x:short") == nil)
    }

    private let today = Day(2026, 12, 16)
    private var snapshot: PhoneSnapshot {
        var s = PhoneSnapshot(madeAt: Date(timeIntervalSince1970: 1_800_000_000), person: "Anna Meier", isAdmin: false)
        s.documents = [.init(id: "late", title: "Power", sender: "IWB", kind: .bill, owner: nil, date: today, hasFile: true, left: 80, next: 80, due: today.adding(days: -2)),
                       .init(id: "parts", title: "Tax", sender: "", kind: .bill, owner: nil, date: today, hasFile: false, left: 300.35, next: 100.35, due: today.adding(days: 3)),
                       .init(id: "far", title: "Later", sender: "", kind: .bill, owner: nil, date: today, hasFile: false, left: 5, next: 5, due: today.adding(days: 30)),
                       .init(id: "letter", title: "Letter", sender: "", kind: .letter, owner: nil, date: today, hasFile: true)]
        s.tasks = [.init(id: "task", title: "Passport photo", due: today, owner: nil), .init(id: "someday", title: "Sort the cellar", due: nil, owner: nil)]
        s.policies = [.init(id: "policy", insurer: "Mobiliar", kind: .car, number: "1", owner: nil, premium: 700, every: .yearly, termEnd: nil, cancelBy: today.adding(days: 20))]
        s.dates = [.init(id: "soon", title: "Passport", kind: .passport, owner: nil, day: today.adding(days: 10), leadDays: 60),
                   .init(id: "notyet", title: "MFK", kind: .mfk, owner: nil, day: today.adding(days: 100), leadDays: 30)]
        return s
    }

    @Test func theFirstPageShowsWhatIsDueSoonestFirst() {
        let due = snapshot.due(today: today)
        #expect(due.map(\.id) == ["late", "task", "parts", "soon", "policy"])
        #expect(due[0].isOverdue(today: today) && !due[1].isOverdue(today: today))
    }

    @Test func changesShowBeforeTheMacHasThem() {
        let changed = snapshot.applying([PhoneChange(kind: .billPaid, day: today, target: "late"), PhoneChange(kind: .billPaid, day: today, target: "parts"),
                                         PhoneChange(kind: .taskDone, day: today, target: "task"),
                                         PhoneChange(kind: .expense, day: today, title: "Bread", amount: 4.5)])
        #expect(changed.due(today: today).map(\.id) == ["soon", "policy"])
        #expect(changed.documents[0].left == nil && changed.documents[1].left == 200)
        #expect(changed.expenses.first?.title == "Bread" && changed.expenses.first?.owner == "Anna Meier")
    }

    @Test func amountsAndDaysArriveExactly() throws {
        let back = try PhoneCoding.decode(PhoneSnapshot.self, from: PhoneCoding.encode(snapshot))
        #expect(back == snapshot)
    }

    /// The real thing over the Mac's own network: pairing, a question, a stranger.
    @Test func aPhoneTalksToTheServer() async throws {
        let service = "Keystone-test-\(UUID().uuidString.prefix(8))", secret = PhoneLink.newSecret(), id = UUID()
        let server = try PhoneServer(service: service, secret: { $0 == id ? secret : nil }, answer: { phone, request in
            PhoneReply(phone: phone, fileName: request.document, file: Data(count: 3_000_000))
        })
        defer { server.stop() }
        let link = try await PhoneConnection.connect(service: service)
        try await link.open(phone: id, secret: secret)
        let reply = try await link.ask(PhoneRequest(kind: .file, document: "a"))
        #expect(reply.phone == id && reply.fileName == "a" && reply.file?.count == 3_000_000)
        link.close()
        let wrong = try await PhoneConnection.connect(service: service)
        try await wrong.open(phone: id, secret: PhoneLink.newSecret())
        await #expect(throws: (any Error).self) { try await wrong.ask(PhoneRequest(kind: .sync)) }
        let stranger = try await PhoneConnection.connect(service: service)
        await #expect(throws: (any Error).self) { try await stranger.open(phone: UUID(), secret: secret) }
    }
}
