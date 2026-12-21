import CryptoKit
import Foundation
import SwiftData
import KeystoneKit

/// A paired phone (S-072): whose it is, its key, and what it already sent.
@Model
final class PhoneDevice {
    var uuid: UUID = UUID()
    var name: String = ""
    var key: Data = Data()
    /// The Mac's owner's own phone, which gets everything.
    var isOwners: Bool = false
    /// Else the member's `AppModel.phoneID`. What the phone gets follows their role now, not when it was paired.
    var person: String = ""
    var lastSync: Date?
    /// The latest changes applied, so one sent twice (the answer got lost) counts once.
    var applied: [String] = []
    /// What its changes added, as "change id=item's phoneID": it may tick or change something before it heard the item's own id.
    var added: [String] = []
    /// Removed here: at its next contact the phone is told to delete what it has, then it's gone for good.
    var removed: Bool = false
    var createdAt: Date = Date.now

    init(name: String, isOwners: Bool, person: String) {
        self.name = name
        self.isOwners = isOwners
        self.person = person
        key = PhoneLink.newSecret()
    }
}

/// The phone being paired: whose it will be, and the code on screen.
struct PhonePairing: Identifiable, Equatable {
    let id = UUID()
    let person: PersistentIdentifier?
    let code: PairingCode
    let until: Date
    /// The phone's name once it has paired.
    var paired: String?
}

enum PhoneSignInPlace: Identifiable {
    case window, settings
    var id: Self { self }
}

/// The phones' side of the Mac (S-072). A phone asks with its own key, whoever is signed in at the Mac, so nothing here
/// may use `inView`, `mayRead` or `memberSession`: what a phone gets is decided by `PhoneScope` alone.
extension AppModel {
    /// What a phone may have: everything (nil owner), or one member's things.
    struct PhoneScope {
        let member: Member?
        let name: String
        func holds(_ owner: Member?) -> Bool {
            Access.allows(owner: owner?.persistentModelID, signedIn: member?.persistentModelID)
        }
    }

    var phones: [PhoneDevice] { fetch(PhoneDevice.self).filter { !$0.removed }.sorted { $0.createdAt < $1.createdAt } }

    /// nil when its member was deleted: then the phone gets nothing more.
    func scope(of phone: PhoneDevice) -> PhoneScope? {
        guard !phone.removed else { return nil }
        if phone.isOwners { return PhoneScope(member: nil, name: "") }
        guard let member = members.first(where: { Self.phoneID($0) == phone.person }) else { return nil }
        return PhoneScope(member: member.accessRole == .admin ? nil : member, name: member.name)
    }

    /// An item's name on phones: stable, and nothing the phone could guess others from.
    static func phoneID(_ item: some PersistentModel) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(item.persistentModelID)) ?? Data()
        return SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Signing in on a phone

    /// Opens Sign In on a Phone. Someone signed in gets the code for themselves; an admin picks whose phone it is, so a
    /// child's phone doesn't get everything by accident.
    func signInOnPhone(in place: PhoneSignInPlace) {
        guard !isLocked else { return }
        if let own = memberSession { pairPhone(for: member(own)) } else if members.isEmpty { pairPhone(for: nil) } else { phonePairing = nil }
        phoneSignIn = place
    }

    /// Shows a code for one phone, good for five minutes. A member only gets one for themselves.
    func pairPhone(for member: Member?, now: Date = .now) {
        guard !isLocked, !isRestricted || (member != nil && member?.persistentModelID == memberSession) else { return }
        if settings.phoneService.isEmpty {
            // A random name: everyone on the Wi-Fi can see it.
            settings.phoneService = "Keystone-" + UUID().uuidString.prefix(8).lowercased()
            save()
        }
        phonePairing = PhonePairing(person: member?.persistentModelID, code: PairingCode(service: settings.phoneService),
                                    until: now.addingTimeInterval(PairingCode.lifetime))
        servePhones()
    }

    /// Closes the code. Without any phone, the Mac stops listening.
    func endPairing() {
        phonePairing = nil
        phoneSignIn = nil
        if fetch(PhoneDevice.self).isEmpty { stopPhones() }
    }

    func remove(_ phone: PhoneDevice) {
        guard !isRestricted else { return }
        phone.removed = true
        phone.applied = []
        phone.added = []
        save()
    }

    // MARK: Listening

    /// Answers phones on the Wi-Fi while there is one, or one is being paired.
    func servePhones() {
        guard phoneServer == nil, !settings.phoneService.isEmpty, phonePairing != nil || !fetch(PhoneDevice.self).isEmpty else { return }
        do {
            phoneServer = try PhoneServer(service: settings.phoneService,
                                          secret: { [weak self] in await self?.phoneSecret($0) },
                                          answer: { [weak self] in await self?.answer(phone: $0, $1) ?? PhoneReply(problem: .failed) },
                                          failed: { [weak self] error in Task { @MainActor in self?.phonesFailed(error) } })
            phoneProblem = nil
        } catch { phonesFailed(error) }
    }

    func stopPhones() {
        phoneServer?.stop()
        phoneServer = nil
    }

    private func phonesFailed(_ error: Error) {
        stopPhones()
        phoneProblem = error.localizedDescription
        Task {
            try? await Task.sleep(for: .seconds(30))
            servePhones()
        }
    }

    /// The key for a caller: the pairing code's for a new phone, its own for a paired one.
    func phoneSecret(_ phone: UUID?, now: Date = .now) -> Data? {
        guard let phone else {
            guard let pairing = phonePairing, pairing.paired == nil, pairing.until > now else { return nil }
            return pairing.code.secret
        }
        return fetch(PhoneDevice.self).first { $0.uuid == phone }?.key
    }

    // MARK: Answering

    func answer(phone id: UUID?, _ request: PhoneRequest, now: Date = .now) -> PhoneReply {
        guard let id else { return request.kind == .pair ? pair(request, now: now) : PhoneReply(problem: .failed) }
        guard let phone = fetch(PhoneDevice.self).first(where: { $0.uuid == id }) else { return PhoneReply(problem: .failed) }
        guard let scope = scope(of: phone) else {
            context.delete(phone)
            save()
            return PhoneReply(problem: .removed)
        }
        switch request.kind {
        case .pair: return PhoneReply(problem: .failed)
        case .sync:
            let done = apply(request.changes ?? [], from: phone, scope: scope)
            phone.lastSync = now
            save()
            return PhoneReply(snapshot: snapshot(for: scope, now: now), done: done)
        case .file: return file(request.document, for: scope)
        }
    }

    private func pair(_ request: PhoneRequest, now: Date) -> PhoneReply {
        // The code works once: a second phone that got in with it finds it used.
        guard let pairing = phonePairing, pairing.paired == nil, pairing.until > now else { return PhoneReply(problem: .failed) }
        let member = member(pairing.person)
        guard pairing.person == nil || member != nil else { return PhoneReply(problem: .failed) }
        let name = String((request.name ?? "").prefix(40))
        let phone = PhoneDevice(name: name.isEmpty ? "Phone" : name, isOwners: pairing.person == nil, person: member.map(Self.phoneID) ?? "")
        phone.lastSync = now
        context.insert(phone)
        save()
        phonePairing?.paired = phone.name
        return PhoneReply(phone: phone.uuid, key: phone.key, snapshot: scope(of: phone).map { snapshot(for: $0, now: now) })
    }

    private func file(_ document: String?, for scope: PhoneScope) -> PhoneReply {
        guard let paper = fetch(Document.self).first(where: { Self.phoneID($0) == document }), scope.holds(paper.member), filer.exists(paper.path) else {
            return PhoneReply(problem: .notFound)
        }
        let url = filer.url(paper.path)
        // base64 makes a file a third longer, and the whole answer must fit one frame.
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < PhoneLink.maxFrame / 4 * 3 - 4096 else {
            return PhoneReply(problem: .tooLarge)
        }
        guard let data = try? Data(contentsOf: url) else { return PhoneReply(problem: .notFound) }
        return PhoneReply(fileName: url.lastPathComponent, file: data)
    }

    /// Everything this phone's person may see, and nothing else.
    func snapshot(for scope: PhoneScope, now: Date = .now) -> PhoneSnapshot {
        let today = Day(now)
        func mine<T: PersistentModel>(_ type: T.Type, _ owner: KeyPath<T, Member?>) -> [T] { fetch(type).filter { scope.holds($0[keyPath: owner]) } }
        var all = PhoneSnapshot(madeAt: now, person: scope.name, isAdmin: scope.member == nil)
        all.people = members.filter { scope.member == nil || $0 === scope.member }.map { person in
            .init(id: Self.phoneID(person), name: person.name, birthDate: person.birthDate, bloodType: person.bloodType, allergies: person.allergies,
                  conditions: person.conditions, familyDoctor: person.familyDoctor, emergencyContact: person.emergencyContact,
                  medicines: person.medicines.filter { !$0.hasStopped(today: today) }.sorted { $0.createdAt < $1.createdAt }
                      .map { $0.strength.isEmpty ? $0.name : "\($0.name) \($0.strength)" })
        }
        all.documents = mine(Document.self, \.member).sorted { $0.date > $1.date }.map { paper in
            let open = paper.isOpenBill
            return .init(id: Self.phoneID(paper), title: paper.title, sender: paper.sender, kind: paper.kind, owner: paper.member?.name, date: paper.date,
                         hasFile: filer.exists(paper.path), left: open ? paper.amountLeft : nil, next: open ? paper.nextAmount : nil,
                         due: open ? paper.nextDueDate : nil)
        }
        all.policies = mine(InsurancePolicy.self, \.member).filter { !$0.hasEnded(today: today) }.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }.map {
            .init(id: Self.phoneID($0), insurer: $0.insurer, kind: $0.kind, number: $0.policyNumber, owner: $0.member?.name, premium: $0.premium,
                  every: $0.premiumRecurrence, termEnd: $0.termEnd, cancelBy: isCancelling($0) ? nil : $0.nextDeadline(today: today)?.cancelBy)
        }
        all.contracts = mine(Contract.self, \.member).filter { !$0.hasEnded(today: today) }.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }.map {
            .init(id: Self.phoneID($0), provider: $0.provider, kind: $0.kind, number: $0.customerNumber, owner: $0.member?.name, cost: $0.cost,
                  every: $0.costRecurrence, termEnd: $0.termEnd, cancelBy: isCancelling($0) ? nil : $0.nextDeadline(today: today)?.cancelBy)
        }
        all.dates = mine(ImportantDate.self, \.member).map {
            .init(id: Self.phoneID($0), title: $0.title, kind: $0.kind, owner: $0.member?.name, day: $0.next(today: today), leadDays: $0.leadDays)
        }.filter { $0.day >= today }.sorted { $0.day < $1.day }
        all.tasks = AppModel.ordered(mine(TaskItem.self, \.member).filter { !$0.isDone }).map {
            .init(id: Self.phoneID($0), title: $0.title, due: $0.due, owner: $0.member?.name)
        }
        all.appointments = mine(Appointment.self, \.member).filter { !$0.time.hasPassed(now: now) }.sorted { $0.start < $1.start }.map {
            .init(id: Self.phoneID($0), title: $0.title, place: $0.place, start: $0.start, end: $0.end, isAllDay: $0.isAllDay, owner: $0.member?.name,
                  firstDay: $0.isAllDay ? Day($0.start) : nil, lastDay: $0.isAllDay ? Day($0.end) : nil, person: $0.member.map(Self.phoneID),
                  notes: $0.notes, remind: $0.remindMinutesBefore)
        }
        all.takesAppointments = true
        // The one list that isn't about whose it is: everybody buys for the household.
        all.shopping = AppModel.ordered(shoppingItems).filter { ($0.boughtOn ?? today) >= today.adding(days: -Shopping.boughtDays) }.map {
            .init(id: Self.phoneID($0), name: $0.name, group: $0.groupName, price: $0.price, notes: $0.notes.isEmpty ? nil : $0.notes,
                  addedBy: $0.addedBy.isEmpty ? nil : $0.addedBy, boughtOn: $0.boughtOn)
        }
        let entries = mine(Entry.self, \.member).filter { $0.kind == .expense }
        all.expenses = entries.filter { !$0.recurrence.isRecurring && $0.date <= today && $0.date >= today.adding(days: -60) }.sorted { $0.date > $1.date }.map {
            .init(id: Self.phoneID($0), title: $0.summary, category: $0.category, amount: $0.amount, day: $0.date, owner: $0.member?.name)
        }
        all.categories = Categories.suggestions(for: .expense, used: entries.map(\.category))
        return all
    }

    // MARK: What was done on the phone

    /// Applies each change once. Returns those dealt with; one about something gone, or not theirs, is dealt with too:
    /// the phone forgets it and shows what the Mac has.
    private func apply(_ changes: [PhoneChange], from phone: PhoneDevice, scope: PhoneScope) -> [UUID] {
        var done: [UUID] = []
        for change in changes {
            if phone.applied.contains(change.id.uuidString) { done.append(change.id); continue }
            var change = change
            if let target = change.target, let known = phone.added.last(where: { $0.hasPrefix(target + "=") }) { change.target = String(known.dropFirst(target.count + 1)) }
            var new: (any PersistentModel)?
            guard apply(change, scope: scope, new: &new) else { continue }
            if let new {
                // Its lasting id comes with saving.
                save()
                phone.added = (phone.added + ["\(change.id.uuidString)=\(Self.phoneID(new))"]).suffix(200)
            }
            phone.applied = (phone.applied + [change.id.uuidString]).suffix(1000)
            done.append(change.id)
        }
        return done
    }

    /// False only when it should be tried again, like a scan that couldn't be written. `new` is what it added and may be changed again.
    private func apply(_ change: PhoneChange, scope: PhoneScope, new: inout (any PersistentModel)?) -> Bool {
        let title = (change.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let owner = scope.member ?? members.first { Self.phoneID($0) == change.person }
        switch change.kind {
        case .expense:
            guard let amount = change.amount, amount > 0 else { return true }
            let category = Categories.normalize(change.category ?? "")
            context.insert(Entry(summary: title.isEmpty ? category : title, category: category.isEmpty ? "Other" : category, amount: amount.cents,
                                 kind: .expense, date: change.day ?? .today, member: owner))
        case .task:
            guard !title.isEmpty else { return true }
            let task = TaskItem(title: title, due: change.day)
            context.insert(task)
            task.member = owner
            new = task
        case .taskDone:
            guard let task = fetch(TaskItem.self).first(where: { Self.phoneID($0) == change.target }), scope.holds(task.member), !task.isDone else { return true }
            finish(task, on: change.day ?? .today)
        case .billPaid:
            guard let bill = fetch(Document.self).first(where: { Self.phoneID($0) == change.target }), scope.holds(bill.member), bill.isOpenBill,
                  bill.nextDueDate == change.due else { return true }
            payNext(bill, on: change.day ?? .today)
        case .scan: return keepScan(change, from: scope.name)
        case .appointment:
            guard !title.isEmpty, let time = change.time() else { return true }
            let appointment = Appointment(title: title, start: time.start, end: time.end)
            context.insert(appointment)
            fill(appointment, title, time, change, owner: owner)
            new = appointment
        case .appointmentChanged:
            guard !title.isEmpty, let time = change.time(), let appointment = appointment(change.target, scope) else { return true }
            fill(appointment, title, time, change, owner: owner)
        case .appointmentDeleted:
            guard let appointment = appointment(change.target, scope) else { return true }
            // No Undo or notice: whoever sits at the Mac didn't do it, and may not see it.
            remove(appointment)
            scheduleCalendarSync()
        case .shopping:
            guard !title.isEmpty else { return true }
            new = want(title, group: change.category.flatMap(ShoppingGroup.init), price: price(change), notes: change.notes ?? "", addedBy: scope.name)
        case .shoppingChanged:
            guard !title.isEmpty, let item = shoppingItem(phoneID: change.target) else { return true }
            item.name = title
            item.group = change.category.flatMap(ShoppingGroup.init) ?? ShoppingGroup.guess(title)
            item.price = price(change)
            item.notes = change.notes ?? ""
        case .shoppingBought: shoppingItem(phoneID: change.target)?.boughtOn = change.day
        case .shoppingDeleted:
            if let item = shoppingItem(phoneID: change.target) { context.delete(item) }
        }
        return true
    }

    private func shoppingItem(phoneID id: String?) -> ShoppingItem? { shoppingItems.first { Self.phoneID($0) == id } }

    private func price(_ change: PhoneChange) -> Decimal? { change.amount.flatMap { $0 > 0 ? $0.cents : nil } }

    private func appointment(_ id: String?, _ scope: PhoneScope) -> Appointment? {
        fetch(Appointment.self).first { Self.phoneID($0) == id && scope.holds($0.member) }
    }

    private func fill(_ appointment: Appointment, _ title: String, _ time: AppointmentTime, _ change: PhoneChange, owner: Member?) {
        appointment.title = title
        appointment.start = time.start
        appointment.end = time.end
        appointment.isAllDay = time.isAllDay
        appointment.place = (change.place ?? "").trimmingCharacters(in: .whitespaces)
        appointment.notes = change.notes ?? ""
        appointment.remindMinutesBefore = change.remind
        appointment.member = owner
        appointment.updatedAt = .now
        scheduleCalendarSync()
    }

    /// A scan joins the Mac's Inbox under a name of our own, where an admin approves it (S-068).
    private func keepScan(_ change: PhoneChange, from person: String) -> Bool {
        let type = ((change.fileName ?? "") as NSString).pathExtension.lowercased()
        guard let file = change.file, !file.isEmpty, ["pdf", "jpg", "jpeg", "png", "heic"].contains(type) else { return true }
        let when = Date.now.formatted(Date.VerbatimFormatStyle(format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits)",
                                                               timeZone: .current, calendar: .current))
        let who = person.filter { $0.isLetter || $0 == " " }.trimmingCharacters(in: .whitespaces)
        let name = ["Scan", who, when].filter { !$0.isEmpty }.joined(separator: " ") + "." + type
        do {
            try FileManager.default.createDirectory(at: inboxFolder, withIntermediateDirectories: true)
            try file.write(to: filer.url(filer.freePath("\(Inbox.folderName)/\(name)", current: nil)), options: .atomic)
            return true
        } catch { return false }
    }
}
