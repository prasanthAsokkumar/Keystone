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

/// What the sick days form holds while someone types (S-036).
struct SickLeaveDraft: Equatable {
    var editing: PersistentIdentifier?
    var member: PersistentIdentifier?
    var from = Day.today.date()
    var hasTo = true
    var to = Day.today.date()
    var isAccident = false
    var reason = ""
    var informed = false
    var certificateSent = false
    var notes = ""
    var showErrors = false

    var datesError: String? {
        hasTo && Day(to) < Day(from) ? String(localized: "The last day off can’t be before the first.") : nil
    }
    var isValid: Bool { datesError == nil }

    init(member: PersistentIdentifier? = nil) {
        self.member = member
    }

    init(leave: SickLeave) {
        editing = leave.persistentModelID
        member = leave.member?.persistentModelID
        from = leave.from.date()
        hasTo = leave.to != nil
        to = (leave.to ?? .today).date()
        isAccident = leave.isAccident
        reason = leave.reason
        informed = leave.informed
        certificateSent = leave.certificateSent
        notes = leave.notes
    }
}

/// One step to take while off sick, ticked when done.
struct SickStep: Identifiable, Equatable {
    enum Tick { case informed, certificate }
    let id: String
    let title: String
    let detail: String
    let isDone: Bool
    /// Overdue or needed now.
    let isUrgent: Bool
    /// What ticking it sets; nil for steps someone else takes.
    let tick: Tick?
}

extension AppModel {
    func job(_ id: PersistentIdentifier?) -> Employment? { id.flatMap { context.model(for: $0) as? Employment } }
    func sickLeave(_ id: PersistentIdentifier?) -> SickLeave? { id.flatMap { context.model(for: $0) as? SickLeave } }

    /// A member's jobs, current ones first.
    func jobs(of member: Member, today: Day = .today) -> [Employment] {
        fetch(Employment.self).filter { $0.member === member }
            .sorted { ($0.hasEnded(today: today) ? 1 : 0, $0.createdAt) < ($1.hasEnded(today: today) ? 1 : 0, $1.createdAt) }
    }

    func currentJob(of member: Member, today: Day = .today) -> Employment? {
        jobs(of: member, today: today).first { !$0.hasEnded(today: today) }
    }

    func sickLeaves(of member: Member) -> [SickLeave] {
        fetch(SickLeave.self).filter { $0.member === member }.sorted { $0.from > $1.from }
    }

    func ongoingLeave(of member: Member, today: Day = .today) -> SickLeave? {
        sickLeaves(of: member).first { $0.spell.isOngoing(today: today) }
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

    /// Deletes a job; its sick days stay. Undo brings it back with its links.
    func delete(_ job: Employment) {
        if jobForm?.editing == job.persistentModelID { jobForm = nil }
        let leaves = job.sickLeaves.map(\.persistentModelID)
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
            for id in leaves { model.sickLeave(id)?.job = restored }
            model.save()
            model.notice = nil
        }
    }

    func newSickLeave(for member: Member? = nil) {
        closeForms()
        sickLeaveForm = SickLeaveDraft(member: (member ?? shownMember)?.persistentModelID)
        sidebar = .household
    }

    func edit(_ leave: SickLeave) {
        closeForms()
        sickLeaveForm = SickLeaveDraft(leave: leave)
    }

    @discardableResult
    func saveSickLeaveForm() -> SickLeave? {
        guard var draft = sickLeaveForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            sickLeaveForm = draft
            return nil
        }
        let leave = sickLeave(draft.editing) ?? {
            let created = SickLeave(from: Day(draft.from))
            context.insert(created)
            return created
        }()
        let member = member(draft.member)
        if leave.member !== member || leave.job == nil {
            leave.job = member.flatMap { m in jobs(of: m, today: Day(draft.from)).first { !$0.hasEnded(today: Day(draft.from)) } }
        }
        leave.member = member
        leave.from = Day(draft.from)
        leave.to = draft.hasTo ? Day(draft.to) : nil
        leave.isAccident = draft.isAccident
        leave.reason = draft.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        leave.informed = draft.informed
        leave.certificateSent = draft.certificateSent
        leave.notes = draft.notes
        save()
        sidebar = .household
        if let member { householdMember = member.persistentModelID }
        sickLeaveForm = nil
        return leave
    }

    func delete(_ leave: SickLeave) {
        if sickLeaveForm?.editing == leave.persistentModelID { sickLeaveForm = nil }
        let c = (leave.member, leave.job, leave.from, leave.to, leave.isAccident, leave.reason, leave.informed,
                 leave.certificateSent, leave.notes, leave.createdAt)
        context.delete(leave)
        save()
        registerUndo(String(localized: "Delete Sick Days"), notice: String(localized: "Deleted the sick days from \(Formats.date(c.2))")) { model in
            let l = SickLeave(from: c.2)
            l.member = c.0; l.job = c.1; l.to = c.3; l.isAccident = c.4; l.reason = c.5; l.informed = c.6
            l.certificateSent = c.7; l.notes = c.8; l.createdAt = c.9
            model.context.insert(l)
            model.save()
            model.notice = nil
        }
    }

    // MARK: Ill today

    /// "Ill today" or "Accident": starts a time off from today, so the steps show. Nothing when already off.
    @discardableResult
    func reportSick(_ member: Member, accident: Bool = false, today: Day = .today) -> SickLeave? {
        guard ongoingLeave(of: member, today: today) == nil else { return nil }
        let leave = SickLeave(from: today)
        leave.member = member
        leave.job = currentJob(of: member, today: today)
        leave.isAccident = accident
        context.insert(leave)
        save()
        let id = leave.persistentModelID
        registerUndo(accident ? String(localized: "Accident") : String(localized: "Ill Today"),
                     notice: String(localized: "\(member.name) is off from today. Get well soon.")) { model in
            if let leave = model.sickLeave(id) {
                model.context.delete(leave)
                model.save()
            }
            model.notice = nil
        }
        return leave
    }

    /// "Back at work": today is the last day off.
    func backAtWork(_ leave: SickLeave, today: Day = .today) {
        let old = leave.to
        leave.to = max(leave.from, today)
        save()
        let id = leave.persistentModelID
        registerUndo(String(localized: "Back at Work"),
                     notice: String(localized: "Back at work after \(Self.daysText(leave.spell.days(today: today))).")) { model in
            model.sickLeave(id)?.to = old
            model.save()
            model.notice = nil
        }
    }

    func setDone(_ tick: SickStep.Tick, of leave: SickLeave, _ done: Bool) {
        switch tick {
        case .informed: leave.informed = done
        case .certificate: leave.certificateSent = done
        }
        save()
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

    /// What to do while off sick, in order, with what's done ticked.
    func steps(for leave: SickLeave, today: Day = .today) -> [SickStep] {
        var steps: [SickStep] = []
        if let job = leave.job {
            let contact = job.firstContact
            let reach = job.reportBy == .email && !contact.email.isEmpty ? contact.email : (contact.phone.isEmpty ? contact.email : contact.phone)
            steps.append(SickStep(id: "informed", title: Self.reportRule(job),
                                  detail: [contact.name, reach].filter { !$0.isEmpty }.joined(separator: " · "),
                                  isDone: leave.informed, isUrgent: !leave.informed, tick: .informed))
        } else {
            steps.append(SickStep(id: "informed", title: String(localized: "Tell your employer"),
                                  detail: String(localized: "Add the job under Work to see here whom to call."),
                                  isDone: leave.informed, isUrgent: !leave.informed, tick: .informed))
        }
        if leave.isAccident {
            let insurer = leave.job?.accidentInsurer ?? ""
            steps.append(SickStep(id: "accident", title: String(localized: "Report the accident to the employer"),
                                  detail: insurer.isEmpty
                                    ? String(localized: "They report it to their accident insurer (UVG), e.g. Suva; treatment and pay are covered from there.")
                                    : String(localized: "They report it to \(insurer); treatment and pay are covered from there."),
                                  isDone: leave.informed, isUrgent: false, tick: nil))
        }
        let day = leave.certificateFromDay
        let due = leave.spell.certificateDue(fromDay: day)
        steps.append(SickStep(id: "certificate", title: String(localized: "Doctor’s certificate from day \(day)"),
                              detail: due <= today
                                ? String(localized: "Needed now: day \(day) was \(Formats.date(due))")
                                : String(localized: "Needed if still off on \(Formats.date(due))"),
                              isDone: leave.certificateSent, isUrgent: leave.spell.needsCertificate(today: today, fromDay: day),
                              tick: .certificate))
        if let insurer = leave.job?.sickPayInsurer, !insurer.isEmpty, leave.spell.days(today: today) >= 14 {
            steps.append(SickStep(id: "sickpay", title: String(localized: "The employer reports a longer absence to \(insurer)"),
                                  detail: String(localized: "Ask HR whether they have done it; the daily allowance starts after the waiting time."),
                                  isDone: false, isUrgent: false, tick: nil))
        }
        return steps
    }

    /// A short message to work, ready to paste into a text or email.
    func sickMessage(for leave: SickLeave, today: Day = .today) -> String {
        let first = leave.job?.firstContact.name.split(separator: " ").first.map(String.init) ?? ""
        let greeting = first.isEmpty ? String(localized: "Hello") : String(localized: "Hello \(first)")
        let body = leave.isAccident
            ? String(localized: "I’ve had an accident and can’t work today (\(Formats.date(today))).")
            : String(localized: "I’m ill and can’t work today (\(Formats.date(today))).")
        let certificate = String(localized: "I’ll keep you posted and send a doctor’s certificate if I’m off from day \(leave.certificateFromDay).")
        return "\(greeting)\n\n\(body) \(certificate)\n\n\(String(localized: "Kind regards"))\n\(leave.member?.name ?? "")"
    }

    func copySickMessage(for leave: SickLeave, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(sickMessage(for: leave), forType: .string)
        notice = Notice(text: String(localized: "Message copied: paste it into a text or email."))
    }

    /// "1 day", "3 days".
    static func daysText(_ n: Int) -> String { Formats.inflected(AttributedString(localized: "^[\(n) day](inflect: true)")) }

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
