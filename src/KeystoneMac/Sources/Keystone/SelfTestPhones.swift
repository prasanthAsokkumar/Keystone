import Foundation
import SwiftData
import KeystoneKit

/// S-072: pairing over the real network, what each phone gets, and what comes back from it.
extension SelfTest {
    static func runPhones(_ model: AppModel) async {
        let context = model.context, today = Day.today
        let me = Member(name: "Selftest Phone One"), other = Member(name: "Selftest Phone Two")
        context.insert(me); context.insert(other)
        var made: [any PersistentModel] = []
        for (who, owner) in [("own", me), ("theirs", other), ("shared", nil)] as [(String, Member?)] {
            let name = "Telefontest \(who)"
            func add<T: PersistentModel>(_ item: T, _ path: ReferenceWritableKeyPath<T, Member?>) { context.insert(item); item[keyPath: path] = owner; made.append(item) }
            let bill = Document(title: name, kind: .bill, date: today)
            bill.amount = 90; bill.dueDate = today
            add(bill, \.member)
            add(Entry(summary: name, category: "Telefontest \(who)", amount: 5, kind: .expense, date: today), \.member)
            add(InsurancePolicy(insurer: name, kind: .other), \.member)
            add(Contract(provider: name, kind: .other), \.member)
            add(ImportantDate(title: name, kind: .other, date: today), \.member)
            add(TaskItem(title: name, due: today), \.member)
            add(Appointment(title: name, start: .now.addingTimeInterval(3600), end: .now.addingTimeInterval(7200)), \.member)
        }
        model.save()
        func item<T: PersistentModel>(_ type: T.Type, _ who: Int) -> T { made.compactMap { $0 as? T }[who] }
        let paper = model.filer.url("Selftest phone.txt")
        try? Data("selftest phone paper".utf8).write(to: paper)
        for who in 0..<3 { item(Document.self, who).path = "Selftest phone.txt" }

        // Pairing, over the Mac's own network.
        check("S-072 nothing listens before a phone is paired", model.phoneServer == nil && model.phoneSecret(nil) == nil)
        model.pairPhone(for: me)
        guard let code = model.phonePairing?.code, let scanned = PairingCode(text: code.text) else { return check("S-072 a code is shown", false) }
        var id: UUID?, key = Data(), first: PhoneSnapshot?
        do {
            let link = try await PhoneConnection.connect(service: scanned.service, timeout: 20)
            try await link.open(phone: nil, secret: scanned.secret)
            let reply = try await link.ask(PhoneRequest(kind: .pair, name: "Selftest iPhone"))
            id = reply.phone; key = reply.key ?? Data(); first = reply.snapshot
            link.close()
        } catch { print("S-072 pairing: \(error)") }
        check("S-072 a phone pairs over the network with the code", id != nil && key.count == 32 && model.phonePairing?.paired == "Selftest iPhone")
        check("S-072 the code works once", model.phoneSecret(nil) == nil && model.answer(phone: nil, PhoneRequest(kind: .pair)).phone == nil)
        model.endPairing()
        guard let id, let first, let phone = model.phones.first(where: { $0.uuid == id }) else { return check("S-072 the phone got its data", false) }
        let again = try? await PhoneConnection.connect(service: scanned.service, timeout: 20)
        try? await again?.open(phone: id, secret: key)
        let synced = try? await again?.ask(PhoneRequest(kind: .sync))
        again?.close()
        check("S-072 a paired phone syncs with its own key", synced?.snapshot?.person == me.name && model.phoneSecret(id) == key && model.phoneSecret(UUID()) == nil)

        // What it holds.
        func text(_ snapshot: PhoneSnapshot?) -> String { snapshot.flatMap { try? PhoneCoding.encode($0) }.flatMap { String(data: $0, encoding: .utf8) } ?? "" }
        let own = text(first)
        check("S-072 a member's phone holds each of their things", !first.isAdmin && [first.documents.map(\.title), first.expenses.map(\.title), first.policies.map(\.insurer),
              first.contracts.map(\.provider), first.dates.map(\.title), first.tasks.map(\.title), first.appointments.map(\.title)].allSatisfy { $0 == ["Telefontest own"] })
        check("S-072 and nothing of anyone else, or shared", !own.contains("theirs") && !own.contains("shared") && !own.contains(other.name) && first.people.map(\.name) == [me.name])
        // Whoever sits at the Mac makes no difference to a phone.
        model.begin(other)
        check("S-072 a phone gets the same while someone else is signed in at the Mac",
              model.answer(phone: id, PhoneRequest(kind: .sync)).snapshot?.documents == first.documents)
        model.begin(nil)
        model.setRole(.admin, of: me)
        let all = text(model.answer(phone: id, PhoneRequest(kind: .sync)).snapshot)
        check("S-072 made an admin, the phone gets everything", all.contains("Telefontest theirs") && all.contains("Telefontest shared"))
        model.setRole(.member, of: me)
        check("S-072 and no longer an admin, only their own", !text(model.answer(phone: id, PhoneRequest(kind: .sync)).snapshot).contains("theirs"))

        // Files.
        func file(_ who: Int) -> PhoneReply { model.answer(phone: id, PhoneRequest(kind: .file, document: AppModel.phoneID(item(Document.self, who)))) }
        check("S-072 their own paper opens on the phone", file(0).file == Data("selftest phone paper".utf8))
        check("S-072 nobody else's does, nor a shared one", file(1).problem == .notFound && file(1).file == nil && file(2).file == nil)

        // Done on the phone.
        func send(_ changes: [PhoneChange]) -> [UUID] { model.answer(phone: id, PhoneRequest(kind: .sync, changes: changes)).done ?? [] }
        let expense = PhoneChange(kind: .expense, day: today, title: "Telefontest Brot", amount: 4.5, category: "Groceries", person: AppModel.phoneID(other))
        let sent = send([expense]) + send([expense])
        let booked = model.fetch(Entry.self).filter { $0.summary == "Telefontest Brot" }
        check("S-072 an expense sent twice is booked once, and is theirs", sent == [expense.id, expense.id] && booked.count == 1
              && booked.first?.member === me && booked.first?.amount == Decimal(string: "4.5"))
        made += booked
        let task = PhoneChange(kind: .task, day: today, title: "Telefontest Aufgabe")
        _ = send([task])
        let added = model.fetch(TaskItem.self).filter { $0.title == "Telefontest Aufgabe" }
        check("S-072 a task from the phone is theirs", added.count == 1 && added.first?.member === me)
        made += added
        let ticks = [0, 1, 2].flatMap { who in
            [PhoneChange(kind: .taskDone, day: today, target: AppModel.phoneID(item(TaskItem.self, who))),
             PhoneChange(kind: .billPaid, day: today, target: AppModel.phoneID(item(Document.self, who)), due: today)]
        }
        let dealt = send(ticks)
        check("S-072 their own task and bill are ticked, nobody else's", dealt.count == 6 && item(TaskItem.self, 0).isDone && item(Document.self, 0).isPaid
              && ![1, 2].contains { item(TaskItem.self, $0).isDone || item(Document.self, $0).isPaid })
        let parts = Document(title: "Telefontest parts", kind: .bill, date: today)
        parts.amount = 200
        context.insert(parts); made.append(parts); parts.member = me
        for month in [0, 1] { let part = Instalment(dueDate: today.adding(months: month), amount: 100); context.insert(part); parts.instalments.append(part) }
        model.save()
        func pay() -> PhoneChange { PhoneChange(kind: .billPaid, day: today, target: AppModel.phoneID(parts), due: today) }
        _ = send([pay(), pay()])
        check("S-072 the same part ticked on two phones is paid once", parts.partsInOrder.map { $0.paidOn != nil } == [true, false])

        // Appointments (S-076).
        func held(_ title: String) -> [Appointment] { model.fetch(Appointment.self).filter { $0.title == title } }
        let at = Calendar.current.startOfDay(for: .now).addingTimeInterval(40 * 86_400 + 36_000)
        var visit = PhoneChange(kind: .appointment, title: " Telefontest Zahnarzt ", person: AppModel.phoneID(other))
        visit.start = at; visit.end = at.addingTimeInterval(1800); visit.place = "Praxis"; visit.notes = "Karte"; visit.remind = 60
        var backwards = visit
        backwards.id = UUID(); backwards.end = at
        _ = send([visit, backwards]); _ = send([visit])
        let visits = held("Telefontest Zahnarzt")
        check("S-076 an appointment from the phone is added once, theirs, and one that ends as it starts isn't", visits.count == 1 && visits.first?.member === me
              && visits.first?.start == at && visits.first?.place == "Praxis" && visits.first?.notes == "Karte" && visits.first?.remindMinutesBefore == 60)
        made += visits
        let shown = model.answer(phone: id, PhoneRequest(kind: .sync)).snapshot
        check("S-076 the phone gets it whole, also when it's weeks away", shown?.takesAppointments == true
              && shown?.appointments.contains { $0.title == "Telefontest Zahnarzt" && $0.notes == "Karte" && $0.remind == 60 && $0.person == AppModel.phoneID(me) } == true)
        var moved = PhoneChange(kind: .appointmentChanged, day: today.adding(days: 50), target: visit.id.uuidString, title: "Telefontest Ferien")
        moved.isAllDay = true; moved.lastDay = today.adding(days: 52)
        _ = send([moved])
        check("S-076 it can be changed by the id the phone gave it, here to three whole days", held("Telefontest Zahnarzt").isEmpty && visits.first?.title == "Telefontest Ferien"
              && visits.first?.isAllDay == true && visits.first.map { Day($0.start) } == today.adding(days: 50) && visits.first.map { Day($0.end) } == today.adding(days: 52)
              && visits.first?.remindMinutesBefore == nil)
        let theirs = AppModel.phoneID(item(Appointment.self, 1)), shared = AppModel.phoneID(item(Appointment.self, 2))
        _ = send([theirs, shared].flatMap { target in
            var change = moved
            change.id = UUID(); change.target = target
            return [change, PhoneChange(kind: .appointmentDeleted, target: target)]
        })
        check("S-076 nobody else's, nor a shared one, can be changed or deleted", held("Telefontest theirs").count == 1 && held("Telefontest shared").count == 1)
        let mine = item(Appointment.self, 0)
        mine.calendarEventKey = "selftest-event"
        model.notice = nil
        _ = send([PhoneChange(kind: .appointmentDeleted, target: AppModel.phoneID(mine))])
        made.removeAll { $0 === mine }
        check("S-076 their own is deleted, with its event in the calendar, and nobody at the Mac is told its name", held("Telefontest own").isEmpty
              && model.settings.deletedEventKeys.contains("selftest-event") && model.notice == nil)
        model.settings.deletedEventKeys.removeAll { $0 == "selftest-event" }
        let quick = PhoneChange(kind: .task, title: "Telefontest schnell")
        _ = send([quick, PhoneChange(kind: .taskDone, day: today, target: quick.id.uuidString)])
        let quickly = model.fetch(TaskItem.self).filter { $0.title == "Telefontest schnell" }
        check("S-076 a task added and ticked before the first sync arrives ticked", quickly.count == 1 && quickly.first?.isDone == true)
        made += quickly

        // The shopping list (S-087): the one thing everybody shares.
        let sofa = ShoppingItem(name: "Telefontest Sofa", group: .home), old = ShoppingItem(name: "Telefontest alt", group: .other)
        [sofa, old].forEach(context.insert)
        sofa.addedBy = other.name; sofa.price = 1_890
        old.boughtOn = today.adding(days: -Shopping.boughtDays - 1)
        model.save()
        made += [sofa, old]
        func list() -> [PhoneSnapshot.Wish] { model.answer(phone: id, PhoneRequest(kind: .sync)).snapshot?.shopping?.filter { $0.name.hasPrefix("Telefontest") } ?? [] }
        check("S-087 a member's phone gets the whole list, without what was bought long ago", list().map(\.name) == ["Telefontest Sofa"]
              && list().first?.addedBy == other.name && list().first?.price == 1_890)
        let milk = PhoneChange(kind: .shopping, title: " Telefontest Milch "), twice = PhoneChange(kind: .shopping, title: "telefontest milch")
        _ = send([milk, twice]); _ = send([milk])
        let milks = model.shoppingItems.filter { $0.name == "Telefontest Milch" }
        check("S-087 an item from the phone is on the list once, with who added it", milks.count == 1 && milks.first?.addedBy == me.name && milks.first?.group == .groceries
              && !model.shoppingItems.contains { $0.name == "telefontest milch" })
        made += milks
        var changed = PhoneChange(kind: .shoppingChanged, target: AppModel.phoneID(sofa), title: "Telefontest Ecksofa", amount: 2_000, category: "home")
        changed.notes = "Grau"
        _ = send([changed, PhoneChange(kind: .shoppingBought, day: today, target: twice.id.uuidString)])
        check("S-087 it can be changed and ticked from the phone, also by the id of the one that was there already", sofa.name == "Telefontest Ecksofa" && sofa.price == 2_000
              && sofa.notes == "Grau" && milks.first?.boughtOn == today && list().last?.boughtOn == today)
        _ = send([PhoneChange(kind: .shoppingBought, target: AppModel.phoneID(milks.first ?? sofa)), PhoneChange(kind: .shoppingDeleted, target: AppModel.phoneID(sofa))])
        made.removeAll { $0 === sofa }
        check("S-087 put back, and deleted", milks.first?.boughtOn == nil && list().map(\.name) == ["Telefontest Milch"])

        // Scans.
        let scan = PhoneChange(kind: .scan, fileName: "../../outside.pdf", file: Data("selftest scan from a phone".utf8))
        let script = PhoneChange(kind: .scan, fileName: "run.command", file: Data("x".utf8))
        let before = Set((try? FileManager.default.contentsOfDirectory(atPath: model.inboxFolder.path)) ?? [])
        let kept = send([scan, script])
        let new = Set((try? FileManager.default.contentsOfDirectory(atPath: model.inboxFolder.path)) ?? []).subtracting(before)
        check("S-072 a scan lands in the Inbox under a name of Keystone's own, anything but a scan doesn't", kept.count == 2 && new.count == 1
              && new.first?.hasPrefix("Scan Selftest Phone One ") == true && new.first?.hasSuffix(".pdf") == true)
        new.forEach { try? FileManager.default.removeItem(at: model.inboxFolder.appending(path: $0)) }

        model.signInOnPhone(in: .window)
        check("S-075 an admin is asked whose phone it is before a code shows", model.phoneSignIn == .window && model.phonePairing == nil)
        model.endPairing()

        // A member signs in only their own phone, and only an admin removes one.
        model.begin(me)
        model.pairPhone(for: nil)
        model.remove(phone)
        check("S-072 a member can't show the owner's code or remove phones", model.phonePairing == nil && !phone.removed)
        model.pairPhone(for: other)
        check("S-075 a member can't show someone else's code", model.phonePairing == nil)
        model.signInOnPhone(in: .window)
        check("S-075 a member gets the code for their own phone at once", model.phonePairing?.person == me.persistentModelID)
        model.closeSheets()
        check("S-075 signing out takes the code away", model.phonePairing == nil && model.phoneSignIn == nil)
        model.begin(nil)

        model.remove(phone)
        let told = model.answer(phone: id, PhoneRequest(kind: .sync))
        check("S-072 a removed phone gets nothing, and is told to delete what it has", told.problem == .removed && told.snapshot == nil
              && model.fetch(PhoneDevice.self).isEmpty && model.phoneSecret(id) == nil)
        // A member who is deleted takes their phone's access along, never turning it into the owner's.
        let orphan = PhoneDevice(name: "x", isOwners: false, person: AppModel.phoneID(other))
        context.insert(orphan)
        for item in made { context.delete(item) }
        model.delete(other)
        check("S-072 a deleted member's phone gets nothing", model.scope(of: orphan) == nil && model.answer(phone: orphan.uuid, PhoneRequest(kind: .sync)).problem == .removed)
        model.stopPhones()
        model.delete(me)
        model.notice = nil
        model.settings.phoneService = ""
        try? FileManager.default.removeItem(at: paper)
        model.save()
    }
}
