import Foundation

// What travels between the Mac and a phone, as JSON (docs/PHONE-SYNC.md). Ids are the Mac's and mean nothing elsewhere.

/// What a phone asks for.
public struct PhoneRequest: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case pair, sync, file }
    public var kind: Kind
    /// The phone's own name when pairing, like "iPhone".
    public var name: String?
    /// Done on the phone since the last sync.
    public var changes: [PhoneChange]?
    /// The document whose file is wanted.
    public var document: String?

    public init(kind: Kind, name: String? = nil, changes: [PhoneChange]? = nil, document: String? = nil) {
        self.kind = kind
        self.name = name
        self.changes = changes
        self.document = document
    }
}

/// What the Mac answers.
public struct PhoneReply: Codable, Sendable {
    public enum Problem: String, Codable, Sendable { case removed, notFound, tooLarge, failed }
    public var problem: Problem?
    /// When pairing: the phone's id and key from now on.
    public var phone: UUID?
    public var key: Data?
    public var snapshot: PhoneSnapshot?
    /// The changes dealt with, so the phone can forget them.
    public var done: [UUID]?
    public var fileName: String?
    public var file: Data?

    public init(problem: Problem? = nil, phone: UUID? = nil, key: Data? = nil, snapshot: PhoneSnapshot? = nil, done: [UUID]? = nil,
                fileName: String? = nil, file: Data? = nil) {
        self.problem = problem
        self.phone = phone
        self.key = key
        self.snapshot = snapshot
        self.done = done
        self.fileName = fileName
        self.file = file
    }
}

/// Something done on the phone. The Mac applies each id once, however often it arrives.
public struct PhoneChange: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case expense, task, taskDone, billPaid, scan, appointment, appointmentChanged, appointmentDeleted
        case shopping, shoppingChanged, shoppingBought, shoppingDeleted }
    public var id = UUID()
    public var kind: Kind
    /// The day it happened: the expense's date, the day a bill was paid or a task done; a new task's due day; an
    /// all-day appointment's first day.
    public var day: Day?
    /// The task, bill or appointment it is about; also the id of the change that added it, if the phone doesn't know better yet.
    public var target: String?
    /// The due day of the bill, or bill part, that was ticked: if the Mac has moved on since, nothing is ticked twice.
    public var due: Day?
    public var title: String?
    public var amount: Decimal?
    public var category: String?
    /// Whose it is, by the Mac's id for the person; a member's phone can't choose.
    public var person: String?
    /// A scan's PDF or picture.
    public var fileName: String?
    public var file: Data?
    /// An appointment, whole, also when only a part of it changed. `start` and `end` for a timed one, `day` and `lastDay` for all day.
    public var start: Date?
    public var end: Date?
    public var isAllDay: Bool?
    public var lastDay: Day?
    public var place: String?
    public var notes: String?
    /// Minutes before it that the Mac reminds; nil for no reminder.
    public var remind: Int?

    public init(kind: Kind, day: Day? = nil, target: String? = nil, due: Day? = nil, title: String? = nil, amount: Decimal? = nil,
                category: String? = nil, person: String? = nil, fileName: String? = nil, file: Data? = nil) {
        self.kind = kind
        self.day = day
        self.target = target
        self.due = due
        self.title = title
        self.amount = amount
        self.category = category
        self.person = person
        self.fileName = fileName
        self.file = file
    }
}

/// Everything a phone shows, as of one moment. It only ever holds what its person may see (`Access`).
public struct PhoneSnapshot: Codable, Equatable, Sendable {
    public var madeAt: Date
    /// Whose phone it is; "" for the Mac's owner.
    public var person: String
    public var isAdmin: Bool
    public var people: [Person] = []
    public var documents: [Paper] = []
    public var policies: [Policy] = []
    public var contracts: [Agreement] = []
    public var dates: [DateItem] = []
    public var tasks: [Job] = []
    public var appointments: [Meeting] = []
    /// One-time expenses of the last weeks.
    public var expenses: [Expense] = []
    public var categories: [String] = []
    /// Whether the Mac takes appointments from the phone: one older than S-076 says nothing.
    public var takesAppointments: Bool?
    /// The household's shopping list, the same on every phone: open items, then those bought lately. nil from a Mac older than S-087,
    /// which can't read its changes either.
    public var shopping: [Wish]?

    public init(madeAt: Date, person: String, isAdmin: Bool) {
        self.madeAt = madeAt
        self.person = person
        self.isAdmin = isAdmin
    }

    public struct Person: Codable, Equatable, Identifiable, Sendable {
        public var id: String, name: String, birthDate: Day?
        public var bloodType: String, allergies: String, conditions: String, familyDoctor: String, emergencyContact: String
        public var medicines: [String]
        public init(id: String, name: String, birthDate: Day?, bloodType: String, allergies: String, conditions: String,
                    familyDoctor: String, emergencyContact: String, medicines: [String]) {
            self.id = id; self.name = name; self.birthDate = birthDate; self.bloodType = bloodType; self.allergies = allergies
            self.conditions = conditions; self.familyDoctor = familyDoctor; self.emergencyContact = emergencyContact; self.medicines = medicines
        }
    }

    public struct Paper: Codable, Equatable, Identifiable, Sendable {
        public var id: String, title: String, sender: String, kind: DocumentKind, owner: String?, date: Day
        public var hasFile: Bool
        /// What is left to pay and the next payment; nil when there is nothing to pay.
        public var left: Decimal?, next: Decimal?, due: Day?
        public init(id: String, title: String, sender: String, kind: DocumentKind, owner: String?, date: Day, hasFile: Bool,
                    left: Decimal? = nil, next: Decimal? = nil, due: Day? = nil) {
            self.id = id; self.title = title; self.sender = sender; self.kind = kind; self.owner = owner; self.date = date
            self.hasFile = hasFile; self.left = left; self.next = next; self.due = due
        }
        public var isOpenBill: Bool { (left ?? 0) > 0 }
    }

    public struct Policy: Codable, Equatable, Identifiable, Sendable {
        public var id: String, insurer: String, kind: InsuranceKind, number: String, owner: String?
        public var premium: Decimal, every: Recurrence, termEnd: Day?, cancelBy: Day?
        public init(id: String, insurer: String, kind: InsuranceKind, number: String, owner: String?, premium: Decimal, every: Recurrence,
                    termEnd: Day?, cancelBy: Day?) {
            self.id = id; self.insurer = insurer; self.kind = kind; self.number = number; self.owner = owner
            self.premium = premium; self.every = every; self.termEnd = termEnd; self.cancelBy = cancelBy
        }
    }

    public struct Agreement: Codable, Equatable, Identifiable, Sendable {
        public var id: String, provider: String, kind: ContractKind, number: String, owner: String?
        public var cost: Decimal, every: Recurrence, termEnd: Day?, cancelBy: Day?
        public init(id: String, provider: String, kind: ContractKind, number: String, owner: String?, cost: Decimal, every: Recurrence,
                    termEnd: Day?, cancelBy: Day?) {
            self.id = id; self.provider = provider; self.kind = kind; self.number = number; self.owner = owner
            self.cost = cost; self.every = every; self.termEnd = termEnd; self.cancelBy = cancelBy
        }
    }

    public struct DateItem: Codable, Equatable, Identifiable, Sendable {
        public var id: String, title: String, kind: ImportantDateKind, owner: String?, day: Day, leadDays: Int
        public init(id: String, title: String, kind: ImportantDateKind, owner: String?, day: Day, leadDays: Int) {
            self.id = id; self.title = title; self.kind = kind; self.owner = owner; self.day = day; self.leadDays = leadDays
        }
    }

    public struct Job: Codable, Equatable, Identifiable, Sendable {
        public var id: String, title: String, due: Day?, owner: String?
        public init(id: String, title: String, due: Day?, owner: String?) {
            self.id = id; self.title = title; self.due = due; self.owner = owner
        }
    }

    public struct Meeting: Codable, Equatable, Identifiable, Sendable {
        public var id: String, title: String, place: String, start: Date, end: Date, isAllDay: Bool, owner: String?
        /// The days of an all-day one, the same wherever the phone is; its `start` and `end` are the Mac's midnights.
        public var firstDay: Day?, lastDay: Day?
        /// Whose it is, by id.
        public var person: String?
        public var notes: String?, remind: Int?
        public init(id: String, title: String, place: String, start: Date, end: Date, isAllDay: Bool, owner: String?, firstDay: Day? = nil,
                    lastDay: Day? = nil, person: String? = nil, notes: String? = nil, remind: Int? = nil) {
            self.id = id; self.title = title; self.place = place; self.start = start; self.end = end; self.isAllDay = isAllDay; self.owner = owner
            self.firstDay = firstDay; self.lastDay = lastDay; self.person = person; self.notes = notes; self.remind = remind
        }

        /// When it is, by the phone's calendar.
        public func time(calendar: Calendar = .current) -> AppointmentTime {
            AppointmentTime(start: isAllDay ? firstDay?.date(calendar: calendar) ?? start : start,
                            end: isAllDay ? lastDay?.date(calendar: calendar) ?? end : end, isAllDay: isAllDay)
        }
    }

    public struct Wish: Codable, Equatable, Identifiable, Sendable {
        /// `group` is a `ShoppingGroup`, as text so one added later still reads.
        public var id: String, name: String, group: String, price: Decimal?, notes: String?, addedBy: String?, boughtOn: Day?
        public init(id: String, name: String, group: String, price: Decimal? = nil, notes: String? = nil, addedBy: String? = nil, boughtOn: Day? = nil) {
            self.id = id; self.name = name; self.group = group; self.price = price; self.notes = notes; self.addedBy = addedBy; self.boughtOn = boughtOn
        }
    }

    public struct Expense: Codable, Equatable, Identifiable, Sendable {
        public var id: String, title: String, category: String, amount: Decimal, day: Day, owner: String?
        public init(id: String, title: String, category: String, amount: Decimal, day: Day, owner: String?) {
            self.id = id; self.title = title; self.category = category; self.amount = amount; self.day = day; self.owner = owner
        }
    }
}

/// One line of the phone's first page.
public struct PhoneDue: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        case bill(amount: Decimal), task, appointment(start: Date, isAllDay: Bool), cancelPolicy, cancelContract, date(ImportantDateKind)
    }
    public let id: String
    public let kind: Kind
    public let title: String
    public let owner: String?
    public let day: Day

    public init(id: String, kind: Kind, title: String, owner: String?, day: Day) {
        self.id = id; self.kind = kind; self.title = title; self.owner = owner; self.day = day
    }

    public func isOverdue(today: Day) -> Bool { day < today }
}

extension PhoneSnapshot {
    /// What to deal with, soonest first, worked out on the phone from today, with the Mac's windows (`AttentionWindow`).
    public func due(today: Day, calendar: Calendar = .current) -> [PhoneDue] {
        var lines: [PhoneDue] = []
        for paper in documents where paper.isOpenBill {
            guard let day = paper.due, AttentionWindow.bill(due: day, today: today) != nil else { continue }
            lines.append(PhoneDue(id: paper.id, kind: .bill(amount: paper.next ?? paper.left ?? 0),
                                  title: paper.sender.isEmpty ? paper.title : paper.sender, owner: paper.owner, day: day))
        }
        for task in tasks {
            guard let day = task.due, day <= today.adding(days: AttentionWindow.billDays) else { continue }
            lines.append(PhoneDue(id: task.id, kind: .task, title: task.title, owner: task.owner, day: day))
        }
        for meeting in appointments {
            let time = meeting.time(calendar: calendar)
            let first = Day(time.start, calendar: calendar), last = Day(time.end, calendar: calendar)
            guard last >= today, first <= today.adding(days: AttentionWindow.billDays) else { continue }
            lines.append(PhoneDue(id: meeting.id, kind: .appointment(start: meeting.start, isAllDay: meeting.isAllDay), title: meeting.title,
                                  owner: meeting.owner, day: max(first, today)))
        }
        for policy in policies {
            guard let day = policy.cancelBy, AttentionWindow.notice(cancelBy: day, today: today) else { continue }
            lines.append(PhoneDue(id: policy.id, kind: .cancelPolicy, title: policy.insurer, owner: policy.owner, day: day))
        }
        for contract in contracts {
            guard let day = contract.cancelBy, AttentionWindow.notice(cancelBy: day, today: today) else { continue }
            lines.append(PhoneDue(id: contract.id, kind: .cancelContract, title: contract.provider, owner: contract.owner, day: day))
        }
        for date in dates where AttentionWindow.date(next: date.day, leadDays: date.leadDays, today: today) {
            lines.append(PhoneDue(id: date.id, kind: .date(date.kind), title: date.title, owner: date.owner, day: date.day))
        }
        return lines.sorted { ($0.day, $0.title) < ($1.day, $1.title) }
    }

    /// The snapshot as it will look once the Mac has these changes, so the phone shows them at once.
    public func applying(_ changes: [PhoneChange]) -> PhoneSnapshot {
        var result = self
        for change in changes {
            let id = change.id.uuidString
            let owner = isAdmin ? people.first { $0.id == change.person }?.name : person
            switch change.kind {
            case .expense:
                result.expenses.insert(Expense(id: id, title: change.title ?? "", category: change.category ?? "", amount: change.amount ?? 0,
                                               day: change.day ?? .today, owner: owner), at: 0)
            case .task:
                result.tasks.append(Job(id: id, title: change.title ?? "", due: change.day, owner: owner))
            case .taskDone:
                result.tasks.removeAll { $0.id == change.target }
            case .billPaid:
                guard let index = result.documents.firstIndex(where: { $0.id == change.target }) else { continue }
                let left = (result.documents[index].left ?? 0) - (result.documents[index].next ?? result.documents[index].left ?? 0)
                result.documents[index].left = left > 0 ? left : nil
                // The next part's day and amount come with the next sync.
                result.documents[index].due = nil
                result.documents[index].next = nil
            case .scan: break
            case .appointment:
                if let time = change.time() { result.appointments.append(result.meeting(id, change, time, owner: owner)) }
            case .appointmentChanged:
                guard let time = change.time(), let index = result.appointments.firstIndex(where: { $0.id == change.target }) else { continue }
                result.appointments[index] = result.meeting(result.appointments[index].id, change, time, owner: owner)
            case .appointmentDeleted:
                result.appointments.removeAll { $0.id == change.target }
            case .shopping:
                let name = change.title ?? ""
                guard result.shopping?.contains(where: { $0.boughtOn == nil && Shopping.key($0.name) == Shopping.key(name) }) == false else { continue }
                result.shopping?.append(Wish(id: id, name: name, group: change.category ?? ShoppingGroup.guess(name).rawValue, price: change.amount,
                                             notes: change.notes, addedBy: person.isEmpty ? nil : person))
            case .shoppingChanged:
                guard let index = result.shopping?.firstIndex(where: { $0.id == change.target }) else { continue }
                result.shopping?[index].name = change.title ?? ""
                result.shopping?[index].group = change.category ?? ShoppingGroup.guess(change.title ?? "").rawValue
                result.shopping?[index].price = change.amount
                result.shopping?[index].notes = change.notes
            case .shoppingBought:
                guard let index = result.shopping?.firstIndex(where: { $0.id == change.target }) else { continue }
                result.shopping?[index].boughtOn = change.day
            case .shoppingDeleted:
                result.shopping?.removeAll { $0.id == change.target }
            }
        }
        return result
    }
}

extension PhoneSnapshot {
    /// Appointments that haven't ended, soonest first.
    public func upcoming(now: Date = .now, calendar: Calendar = .current) -> [Meeting] {
        appointments.map { ($0, $0.time(calendar: calendar)) }.filter { !$0.1.hasPassed(now: now, calendar: calendar) }
            .sorted { ($0.1.start, $0.0.title) < ($1.1.start, $1.0.title) }.map(\.0)
    }

    private func meeting(_ id: String, _ change: PhoneChange, _ time: AppointmentTime, owner: String?) -> Meeting {
        Meeting(id: id, title: change.title ?? "", place: change.place ?? "", start: time.start, end: time.end, isAllDay: time.isAllDay, owner: owner,
                firstDay: change.day, lastDay: change.lastDay ?? change.day, person: change.person, notes: change.notes, remind: change.remind)
    }
}

extension PhoneChange {
    /// When the appointment is, with an all-day one at this calendar's midnights; nil when it can't be, like ending before it starts.
    public func time(calendar: Calendar = .current) -> AppointmentTime? {
        if isAllDay == true {
            guard let day, case let last = lastDay ?? day, last >= day else { return nil }
            return AppointmentTime(start: day.date(calendar: calendar), end: last.date(calendar: calendar), isAllDay: true)
        }
        guard let start, let end, end > start else { return nil }
        return AppointmentTime(start: start, end: end, isAllDay: false)
    }
}

/// The JSON both sides write: dates as ISO 8601 text, files as base64.
public enum PhoneCoding {
    public static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }
}
