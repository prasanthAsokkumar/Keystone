import Foundation
import SwiftData
import KeystoneKit

/// What the important date form holds while someone types (S-021).
struct DateDraft: Equatable {
    var editing: PersistentIdentifier?
    var title = ""
    var kind: ImportantDateKind = .passport
    var member: PersistentIdentifier?
    var date = Day.today.adding(years: 1).date()
    var leadDays = ImportantDateKind.passport.defaultLeadDays
    var repeatMonths = 0
    var notes = ""
    var showErrors = false

    var titleError: String? { nil }
    var isValid: Bool { true }

    /// "Reminder on 1 Feb 2027", or the next time for a repeating date.
    var reminderLine: String {
        let next = ImportantDates.next(Day(date), repeatMonths: repeatMonths, today: .today)
        let remind = ImportantDates.remindOn(next, leadDays: leadDays)
        return next == Day(date)
            ? String(localized: "Reminder on \(Formats.date(remind)).")
            : String(localized: "Next on \(Formats.date(next)), reminder on \(Formats.date(remind)).")
    }

    init(kind: ImportantDateKind = .passport) {
        self.kind = kind
        leadDays = kind.defaultLeadDays
        repeatMonths = kind.defaultRepeatMonths
        if kind == .vignette { date = Day(Day.today.year + 1, 1, 31).date() }
    }

    init(date item: ImportantDate) {
        editing = item.persistentModelID
        title = item.title
        kind = item.kind
        member = item.member?.persistentModelID
        date = item.date.date()
        leadDays = item.leadDays
        repeatMonths = item.repeatMonths
        notes = item.notes
    }
}

extension AppModel {
    var importantDates: [ImportantDate] {
        let today = Day.today
        return fetch(ImportantDate.self).sorted { $0.next(today: today) < $1.next(today: today) }
    }

    func importantDate(_ id: PersistentIdentifier?) -> ImportantDate? { live(id) }

    func newDate(kind: ImportantDateKind = .passport) {
        closeForms()
        dateForm = DateDraft(kind: kind)
        show(.dates)
    }

    func edit(_ item: ImportantDate) {
        closeForms()
        dateForm = DateDraft(date: item)
    }

    @discardableResult
    func saveDateForm() -> ImportantDate? {
        guard var draft = dateForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            dateForm = draft
            return nil
        }
        let item = store(draft)
        show(.dates)
        highlighted = item.persistentModelID
        dateForm = nil
        return item
    }

    func store(_ draft: DateDraft) -> ImportantDate {
        let item = importantDate(draft.editing) ?? {
            let created = ImportantDate(title: "", kind: draft.kind, date: Day(draft.date))
            context.insert(created)
            return created
        }()
        let title = draft.title.trimmingCharacters(in: .whitespaces)
        item.title = title.isEmpty ? String(localized: draft.kind.title) : title
        item.kind = draft.kind
        item.member = member(draft.member)
        item.date = Day(draft.date)
        item.leadDays = draft.leadDays
        item.repeatMonths = draft.repeatMonths
        item.notes = draft.notes
        save()
        return item
    }

    func delete(_ items: [ImportantDate]) {
        guard !items.isEmpty else { return }
        let copies = items.map { ($0.title, $0.kind, $0.member, $0.date, $0.leadDays, $0.repeatMonths, $0.notes, $0.createdAt) }
        if let editing = dateForm?.editing, items.contains(where: { $0.persistentModelID == editing }) { dateForm = nil }
        items.forEach(context.delete)
        save()
        let text = items.count == 1 ? String(localized: "Deleted “\(items[0].title)”") : String(localized: "Deleted \(items.count) dates")
        registerUndo(String(localized: "Delete Date"), notice: text) { model in
            for c in copies {
                let item = ImportantDate(title: c.0, kind: c.1, date: c.3)
                item.member = c.2; item.leadDays = c.4; item.repeatMonths = c.5; item.notes = c.6; item.createdAt = c.7
                model.context.insert(item)
            }
            model.save()
            model.notice = nil
        }
    }
}

extension ImportantDateKind {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .passport: "Passport"
        case .idCard: "ID Card"
        case .drivingLicence: "Driving Licence"
        case .mfk: "Vehicle Inspection (MFK)"
        case .tyres: "Tyre Change"
        case .vignette: "Motorway Vignette"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .passport: "globe.europe.africa"
        case .idCard: "person.text.rectangle"
        case .drivingLicence: "car.side"
        case .mfk: "wrench.and.screwdriver"
        case .tyres: "snowflake"
        case .vignette: "road.lanes"
        case .other: "calendar"
        }
    }
}
