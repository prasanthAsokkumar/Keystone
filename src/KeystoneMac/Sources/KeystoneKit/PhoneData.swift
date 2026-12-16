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
    public enum Kind: String, Codable, Sendable { case expense, task, taskDone, billPaid, scan }
    public var id = UUID()
    public var kind: Kind
    /// The day it happened: the expense's date, the day a bill was paid or a task done; a new task's due day.
    public var day: Day?
    /// The task or bill it is about.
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
        public init(id: String, title: String, place: String, start: Date, end: Date, isAllDay: Bool, owner: String?) {
            self.id = id; self.title = title; self.place = place; self.start = start; self.end = end; self.isAllDay = isAllDay; self.owner = owner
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
            let first = Day(meeting.start, calendar: calendar), last = Day(meeting.end, calendar: calendar)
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
            }
        }
        return result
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
