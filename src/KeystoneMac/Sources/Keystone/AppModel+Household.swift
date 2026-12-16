import AppKit
import Foundation
import SwiftData
import KeystoneKit

/// What the household member form holds while someone types (S-034).
struct MemberDraft: Equatable {
    var editing: PersistentIdentifier?
    var name = ""
    var hasBirthDate = false
    var birthDate = Day(Day.today.year - 30, 1, 1).date()
    var phone = ""
    var email = ""
    var bloodType = ""
    var allergies = ""
    var conditions = ""
    var familyDoctor = ""
    var emergencyContact = ""
    var ahvNumber = ""
    var healthOpen = false
    var moreOpen = false
    var showErrors = false

    var nameError: String? {
        name.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter a name.") : nil
    }
    var isValid: Bool { nameError == nil }

    init() {}

    init(member: Member) {
        editing = member.persistentModelID
        name = member.name
        hasBirthDate = member.birthDate != nil
        birthDate = (member.birthDate ?? Day(Day.today.year - 30, 1, 1)).date()
        phone = member.phone
        email = member.email
        bloodType = member.bloodType
        allergies = member.allergies
        conditions = member.conditions
        familyDoctor = member.familyDoctor
        emergencyContact = member.emergencyContact
        ahvNumber = member.ahvNumber
        // Sections with something in them open with the form.
        healthOpen = ![bloodType, allergies, conditions, familyDoctor, emergencyContact].allSatisfy(\.isEmpty)
        moreOpen = !ahvNumber.isEmpty
    }
}

extension AppModel {
    var members: [Member] { fetch(Member.self).sorted { $0.createdAt < $1.createdAt } }

    /// Whether an item with this member shows in the person view; shared items show only for everyone.
    func inView(_ member: Member?) -> Bool {
        PersonView.shows(item: member?.persistentModelID, person: personView)
    }

    var personViewMember: Member? { member(personView) }

    /// "Everyone" or a member, from the sidebar menu or View ▸ Show.
    func show(person member: Member?) {
        personView = member?.persistentModelID
    }

    /// The member Household shows: the one picked last, or the first.
    var shownMember: Member? {
        let all = visible(members)
        return householdMember.flatMap { id in all.first { $0.persistentModelID == id } } ?? all.first
    }

    func newMember() {
        closeForms()
        memberForm = MemberDraft()
        sidebar = .household
    }

    func edit(_ member: Member) {
        closeForms()
        memberForm = MemberDraft(member: member)
    }

    @discardableResult
    func saveMemberForm() -> Member? {
        guard var draft = memberForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            memberForm = draft
            return nil
        }
        let member = self.member(draft.editing) ?? {
            let created = Member(name: "")
            context.insert(created)
            return created
        }()
        func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        member.name = clean(draft.name)
        member.birthDate = draft.hasBirthDate ? Day(draft.birthDate) : nil
        member.phone = clean(draft.phone)
        member.email = clean(draft.email)
        member.bloodType = clean(draft.bloodType)
        member.allergies = clean(draft.allergies)
        member.conditions = clean(draft.conditions)
        member.familyDoctor = clean(draft.familyDoctor)
        member.emergencyContact = clean(draft.emergencyContact)
        member.ahvNumber = clean(draft.ahvNumber)
        save()
        sidebar = .household
        householdMember = member.persistentModelID
        memberForm = nil
        return member
    }

    /// Deletes a member after the person confirmed. Their medicines and jobs go with them; entries,
    /// documents and everything else they had become shared.
    func delete(_ member: Member) {
        guard !isRestricted else { return }
        if memberForm?.editing == member.persistentModelID { memberForm = nil }
        if householdMember == member.persistentModelID { householdMember = nil }
        if personView == member.persistentModelID { personView = nil }
        let name = member.name
        // The member relationships have no inverse, so SwiftData wouldn't clear them: each item becomes shared here.
        func share<T: PersistentModel>(_ type: T.Type, _ path: ReferenceWritableKeyPath<T, Member?>) {
            for item in fetch(type) where item[keyPath: path] === member { item[keyPath: path] = nil }
        }
        share(Entry.self, \.member)
        share(Document.self, \.member)
        share(InsurancePolicy.self, \.member)
        share(Contract.self, \.member)
        share(ImportantDate.self, \.member)
        share(Warranty.self, \.member)
        share(Debt.self, \.member)
        share(Asset.self, \.member)
        share(PensionAccount.self, \.member)
        share(TaskItem.self, \.member)
        share(Appointment.self, \.member)
        share(HandledCase.self, \.member)
        context.delete(member)
        save()
        notice = Notice(text: String(localized: "Deleted “\(name)”. Their entries and documents are shared now."))
    }

    /// The health fields in the order they're shown, with their labels.
    func healthFields(of member: Member) -> [(label: String, value: String)] {
        [(String(localized: "Blood type"), member.bloodType),
         (String(localized: "Allergies"), member.allergies),
         (String(localized: "Conditions"), member.conditions),
         (String(localized: "Family doctor"), member.familyDoctor),
         (String(localized: "Emergency contact"), member.emergencyContact),
         (String(localized: "AHV number"), member.ahvNumber)]
    }

    func healthSummary(of member: Member) -> String {
        Household.healthSummary(name: member.name, born: member.birthDate.map(Formats.date), fields: healthFields(of: member))
    }

    /// Puts the member's health summary on the clipboard, to paste into a message or a form at the doctor's.
    func copyHealthSummary(of member: Member, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(healthSummary(of: member), forType: .string)
        notice = Notice(text: String(localized: "Copied \(member.name)’s health summary."))
    }
}
