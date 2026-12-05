import Foundation
import SwiftData
import KeystoneKit

/// What the medicine form holds while someone types (S-035).
struct MedicineDraft: Equatable {
    var editing: PersistentIdentifier?
    var name = ""
    var strength = ""
    var member: PersistentIdentifier?
    var reason = ""
    var dose: Decimal = 1
    var unit = String(localized: "tablet")
    var morning = true
    var noon = false
    var evening = false
    var night = false
    var asNeeded = false
    var stockText = ""
    var countedOn = Date.now
    var packText = ""
    var hasPrescription = false
    var prescriptionUntil = Day.today.adding(years: 1).date()
    var prescribedBy = ""
    var hasEnd = false
    var endsOn = Day.today.adding(days: 7).date()
    var notes = ""
    var supplyOpen = false
    var showErrors = false

    var stock: Decimal? { Money.parse(stockText) }
    var packSize: Decimal? { Money.parse(packText) }

    var nameError: String? {
        name.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter the medicine’s name.") : nil
    }
    var timesError: String? {
        asNeeded || morning || noon || evening || night ? nil : String(localized: "Pick when it’s taken, or “Only when needed”.")
    }
    var isValid: Bool { nameError == nil && timesError == nil && dose > 0 }

    var supply: MedicineSupply {
        MedicineSupply(dose: dose, morning: morning, noon: noon, evening: evening, night: night, asNeeded: asNeeded,
                       stock: stock, countedOn: Day(countedOn))
    }

    /// "Enough until 12 Dec 2026", shown under the stock while typing.
    var supplyLine: String? {
        guard stock != nil else { return nil }
        if asNeeded { return String(localized: "Taken only when needed, so there is no running-out date.") }
        return supply.runsOutOn.map { String(localized: "Enough until \(Formats.date($0)).") }
    }

    init(member: PersistentIdentifier? = nil) {
        self.member = member
    }

    init(medicine: Medicine) {
        editing = medicine.persistentModelID
        name = medicine.name
        strength = medicine.strength
        member = medicine.member?.persistentModelID
        reason = medicine.reason
        dose = medicine.dose
        unit = medicine.unit
        morning = medicine.morning
        noon = medicine.noon
        evening = medicine.evening
        night = medicine.night
        asNeeded = medicine.asNeeded
        stockText = medicine.stock.map { Money.number($0, cents: Money.hasCents($0)) } ?? ""
        countedOn = (medicine.countedOn ?? .today).date()
        packText = medicine.packSize.map { Money.number($0, cents: false) } ?? ""
        hasPrescription = medicine.prescriptionUntil != nil
        prescriptionUntil = (medicine.prescriptionUntil ?? Day.today.adding(years: 1)).date()
        prescribedBy = medicine.prescribedBy
        hasEnd = medicine.endsOn != nil
        endsOn = (medicine.endsOn ?? Day.today.adding(days: 7)).date()
        notes = medicine.notes
        supplyOpen = medicine.stock != nil || medicine.packSize != nil || hasPrescription || hasEnd || !prescribedBy.isEmpty || !notes.isEmpty
    }
}

extension AppModel {
    func medicine(_ id: PersistentIdentifier?) -> Medicine? { id.flatMap { context.model(for: $0) as? Medicine } }

    func newMedicine(for member: Member? = nil) {
        closeForms()
        medicineForm = MedicineDraft(member: (member ?? shownMember)?.persistentModelID)
        sidebar = .household
    }

    func edit(_ medicine: Medicine) {
        closeForms()
        medicineForm = MedicineDraft(medicine: medicine)
    }

    @discardableResult
    func saveMedicineForm() -> Medicine? {
        guard var draft = medicineForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            medicineForm = draft
            return nil
        }
        let medicine = medicine(draft.editing) ?? {
            let created = Medicine(name: "")
            context.insert(created)
            return created
        }()
        let oldStock = medicine.stock
        medicine.name = draft.name.trimmingCharacters(in: .whitespaces)
        medicine.strength = draft.strength.trimmingCharacters(in: .whitespaces)
        medicine.member = member(draft.member)
        medicine.reason = draft.reason.trimmingCharacters(in: .whitespaces)
        medicine.dose = draft.dose
        medicine.unit = draft.unit.trimmingCharacters(in: .whitespaces)
        medicine.morning = draft.morning
        medicine.noon = draft.noon
        medicine.evening = draft.evening
        medicine.night = draft.night
        medicine.asNeeded = draft.asNeeded
        medicine.stock = draft.stock
        // A new count is counted on the day given; an unchanged one keeps its day.
        if draft.stock != oldStock || medicine.countedOn == nil { medicine.countedOn = draft.stock == nil ? nil : Day(draft.countedOn) }
        medicine.packSize = draft.packSize
        medicine.prescriptionUntil = draft.hasPrescription ? Day(draft.prescriptionUntil) : nil
        medicine.prescribedBy = draft.prescribedBy.trimmingCharacters(in: .whitespaces)
        medicine.endsOn = draft.hasEnd ? Day(draft.endsOn) : nil
        medicine.notes = draft.notes
        save()
        sidebar = .household
        if let member = medicine.member { householdMember = member.persistentModelID }
        medicineForm = nil
        return medicine
    }

    /// One pack more, counted today. Undo puts the old count back.
    func refill(_ medicine: Medicine, today: Day = .today) {
        guard let pack = medicine.packSize, pack > 0 else { return }
        let (oldStock, oldCounted) = (medicine.stock, medicine.countedOn)
        let next = medicine.supply.refilled(packSize: pack, today: today)
        medicine.stock = next.stock
        medicine.countedOn = next.countedOn
        save()
        let id = medicine.persistentModelID
        registerUndo(String(localized: "Refill"),
                     notice: String(localized: "Refilled \(medicine.name): \(Self.units(next.stock ?? 0)) on hand")) { model in
            if let medicine = model.medicine(id) {
                medicine.stock = oldStock
                medicine.countedOn = oldCounted
                model.save()
            }
            model.notice = nil
        }
    }

    func delete(_ medicine: Medicine) {
        if medicineForm?.editing == medicine.persistentModelID { medicineForm = nil }
        let c = (medicine.name, medicine.strength, medicine.member, medicine.dose, medicine.unit, medicine.morning, medicine.noon,
                 medicine.evening, medicine.night, medicine.asNeeded, medicine.reason, medicine.prescribedBy, medicine.startedOn,
                 medicine.endsOn, medicine.stock, medicine.countedOn, medicine.packSize, medicine.prescriptionUntil,
                 medicine.notes, medicine.createdAt)
        context.delete(medicine)
        save()
        registerUndo(String(localized: "Delete Medicine"), notice: String(localized: "Deleted “\(c.0)”")) { model in
            let m = Medicine(name: c.0)
            m.strength = c.1; m.member = c.2; m.dose = c.3; m.unit = c.4; m.morning = c.5; m.noon = c.6; m.evening = c.7
            m.night = c.8; m.asNeeded = c.9; m.reason = c.10; m.prescribedBy = c.11; m.startedOn = c.12; m.endsOn = c.13
            m.stock = c.14; m.countedOn = c.15; m.packSize = c.16; m.prescriptionUntil = c.17; m.notes = c.18; m.createdAt = c.19
            model.context.insert(m)
            model.save()
            model.notice = nil
        }
    }

    nonisolated static func units(_ value: Decimal) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }
}

extension Medicine {
    /// "1 tablet", "½ tablet".
    var doseText: String {
        let amount = dose == 0.5 ? "½" : dose == 0.25 ? "¼" : AppModel.units(dose)
        return unit.isEmpty ? amount : "\(amount) \(unit)"
    }

    /// "Morning and evening" or "As needed".
    var timesText: String {
        if asNeeded { return String(localized: "As needed") }
        let times = [(morning, String(localized: "morning")), (noon, String(localized: "noon")),
                     (evening, String(localized: "evening")), (night, String(localized: "night"))].filter(\.0).map(\.1)
        guard let last = times.last else { return "" }
        let text = times.count == 1 ? last : String(localized: "\(times.dropLast().joined(separator: ", ")) and \(last)")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
