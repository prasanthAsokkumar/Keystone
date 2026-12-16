import AppKit
import Foundation
import SwiftData
import KeystoneKit

/// What the job form holds while someone types (S-036).
struct EmploymentDraft: Equatable {
    var editing: PersistentIdentifier?
    var member: PersistentIdentifier?
    var employer = ""
    var role = ""
    var workload = 100
    var hasStart = false
    var startedOn = Day.today.date()
    var hasEnd = false
    var endedOn = Day.today.date()
    var phone = ""
    var managerName = ""
    var managerPhone = ""
    var managerEmail = ""
    var hrName = ""
    var hrPhone = ""
    var hrEmail = ""
    var reportBy = SickReportChannel.phone
    var hasReportTime = true
    var reportBefore = Calendar.current.date(from: DateComponents(hour: 8)) ?? .now
    var certificateFromDay = SickPay.usualCertificateDay
    var sickPayInsurer = ""
    var accidentInsurer = ""
    var notes = ""
    var contactsOpen = true
    var moreOpen = false
    var showErrors = false

    var employerError: String? {
        employer.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter the employer’s name.") : nil
    }
    var isValid: Bool { employerError == nil }

    init(member: PersistentIdentifier? = nil) {
        self.member = member
    }

    init(job: Employment) {
        editing = job.persistentModelID
        member = job.member?.persistentModelID
        employer = job.employer
        role = job.role
        workload = job.workload
        hasStart = job.startedOn != nil
        startedOn = (job.startedOn ?? .today).date()
        hasEnd = job.endedOn != nil
        endedOn = (job.endedOn ?? .today).date()
        phone = job.phone
        managerName = job.managerName
        managerPhone = job.managerPhone
        managerEmail = job.managerEmail
        hrName = job.hrName
        hrPhone = job.hrPhone
        hrEmail = job.hrEmail
        reportBy = job.reportBy
        hasReportTime = job.reportBeforeMinutes != nil
        let minutes = job.reportBeforeMinutes ?? 8 * 60
        reportBefore = Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
        certificateFromDay = job.certificateFromDay
        sickPayInsurer = job.sickPayInsurer
        accidentInsurer = job.accidentInsurer
        notes = job.notes
        contactsOpen = true
        moreOpen = !sickPayInsurer.isEmpty || !accidentInsurer.isEmpty || !notes.isEmpty || hasEnd
    }
}

extension AppModel {
    func job(_ id: PersistentIdentifier?) -> Employment? { live(id) }

    /// A member's jobs, current ones first.
    func jobs(of member: Member, today: Day = .today) -> [Employment] {
        fetch(Employment.self).filter { $0.member === member }
            .sorted { ($0.hasEnded(today: today) ? 1 : 0, $0.createdAt) < ($1.hasEnded(today: today) ? 1 : 0, $1.createdAt) }
    }

    func currentJob(of member: Member, today: Day = .today) -> Employment? {
        jobs(of: member, today: today).first { !$0.hasEnded(today: today) }
    }

    // MARK: Forms

    func newJob(for member: Member? = nil) {
        closeForms()
        jobForm = EmploymentDraft(member: (member ?? shownMember)?.persistentModelID)
        sidebar = .household
    }

    func edit(_ job: Employment) {
        closeForms()
        jobForm = EmploymentDraft(job: job)
    }

    @discardableResult
    func saveJobForm() -> Employment? {
        guard var draft = jobForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            jobForm = draft
            return nil
        }
        let job = job(draft.editing) ?? {
            let created = Employment(employer: "")
            context.insert(created)
            return created
        }()
        apply(draft, to: job)
        save()
        sidebar = .household
        if let member = job.member { householdMember = member.persistentModelID }
        jobForm = nil
        return job
    }

    private func apply(_ draft: EmploymentDraft, to job: Employment) {
        func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        job.member = member(draft.member)
        job.employer = clean(draft.employer)
        job.role = clean(draft.role)
        job.workload = min(100, max(1, draft.workload))
        job.startedOn = draft.hasStart ? Day(draft.startedOn) : nil
        job.endedOn = draft.hasEnd ? Day(draft.endedOn) : nil
        job.phone = clean(draft.phone)
        job.managerName = clean(draft.managerName)
        job.managerPhone = clean(draft.managerPhone)
        job.managerEmail = clean(draft.managerEmail)
        job.hrName = clean(draft.hrName)
        job.hrPhone = clean(draft.hrPhone)
        job.hrEmail = clean(draft.hrEmail)
        job.reportBy = draft.reportBy
        let time = Calendar.current.dateComponents([.hour, .minute], from: draft.reportBefore)
        job.reportBeforeMinutes = draft.hasReportTime ? (time.hour ?? 0) * 60 + (time.minute ?? 0) : nil
        job.certificateFromDay = max(1, draft.certificateFromDay)
        job.sickPayInsurer = clean(draft.sickPayInsurer)
        job.accidentInsurer = clean(draft.accidentInsurer)
        job.notes = draft.notes
    }

    /// Deletes a job, with Undo.
    func delete(_ job: Employment) {
        if jobForm?.editing == job.persistentModelID { jobForm = nil }
        let copy = EmploymentDraft(job: job)
        let createdAt = job.createdAt
        let name = job.employer
        context.delete(job)
        save()
        registerUndo(String(localized: "Delete Job"), notice: String(localized: "Deleted “\(name)”")) { model in
            let restored = Employment(employer: copy.employer)
            restored.createdAt = createdAt
            model.context.insert(restored)
            model.apply(copy, to: restored)
            model.save()
            model.notice = nil
        }
    }

    /// "Call Martin Frei before 08:00 on the first day": one whole sentence per way, so it translates.
    nonisolated static func reportRule(_ job: Employment) -> String {
        let contact = job.firstContact.name
        let who = contact.isEmpty ? job.employer : contact
        guard let minutes = job.reportBeforeMinutes else {
            switch job.reportBy {
            case .phone: return String(localized: "Call \(who) on the first day")
            case .email: return String(localized: "Email \(who) on the first day")
            case .text: return String(localized: "Text \(who) on the first day")
            case .portal: return String(localized: "Report it in the staff portal or app on the first day")
            }
        }
        let time = String(format: "%02d:%02d", minutes / 60, minutes % 60)
        switch job.reportBy {
        case .phone: return String(localized: "Call \(who) before \(time) on the first day")
        case .email: return String(localized: "Email \(who) before \(time) on the first day")
        case .text: return String(localized: "Text \(who) before \(time) on the first day")
        case .portal: return String(localized: "Report it in the staff portal or app before \(time) on the first day")
        }
    }

    /// What the law guarantees without a sick pay insurer, as words, or nil.
    func sickPayLine(for job: Employment, today: Day = .today) -> String? {
        if !job.sickPayInsurer.isEmpty {
            return String(localized: "Sick pay insured with \(job.sickPayInsurer): usually 80% of the pay for up to 720 days after a waiting time.")
        }
        guard let start = job.startedOn, !job.hasEnded(today: today), let span = SickPay.bernScale(started: start, today: today) else { return nil }
        let text: String
        switch span {
        case .weeks(let n): text = Formats.inflected(AttributedString(localized: "^[\(n) week](inflect: true)"))
        case .months(let n): text = Formats.inflected(AttributedString(localized: "^[\(n) month](inflect: true)"))
        }
        return String(localized: "No sick pay insurance entered: the law’s minimum this year of service is about \(text) of full pay (Bern scale).")
    }
}
