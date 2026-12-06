import Foundation
import SwiftData

/// Helpers for the S-008 checks of the other areas brought over from the earlier app.
extension SelfTest {
    /// What the made-up Meier fixture holds beyond members, accounts, entries and debts.
    static let fixtureAreas = [
        "documents": 6, "policies": 3, "contracts": 2, "dates": 2, "warranties": 1, "goals": 1, "tasks": 3, "notes": 2,
        "assets": 1, "pension": 2, "medicines": 1, "jobs": 1, "appointments": 2,
    ]

    static func areaCounts(_ model: AppModel) -> [String: Int] {
        [
            "documents": model.fetch(Document.self).count, "policies": model.fetch(InsurancePolicy.self).count,
            "contracts": model.fetch(Contract.self).count, "dates": model.fetch(ImportantDate.self).count,
            "warranties": model.fetch(Warranty.self).count, "goals": model.fetch(SavingsGoal.self).count,
            "tasks": model.fetch(TaskItem.self).count, "notes": model.fetch(Note.self).count,
            "assets": model.fetch(Asset.self).count, "pension": model.fetch(PensionAccount.self).count,
            "medicines": model.fetch(Medicine.self).count, "jobs": model.fetch(Employment.self).count,
            "appointments": model.fetch(Appointment.self).count,
        ]
    }

    /// Takes every brought-over thing out again, so Add What's Missing has something to add.
    static func removeAreas(_ model: AppModel) {
        func clear<T: PersistentModel>(_ type: T.Type) { for item in model.fetch(type) { model.context.delete(item) } }
        clear(Document.self); clear(InsurancePolicy.self); clear(Contract.self); clear(ImportantDate.self)
        clear(Warranty.self); clear(SavingsGoal.self); clear(TaskItem.self); clear(Note.self); clear(Asset.self)
        clear(PensionAccount.self); clear(Medicine.self); clear(Employment.self); clear(SickLeave.self)
        clear(Appointment.self); clear(Debt.self)
        for member in model.fetch(Member.self) { member.phone = "" }
        model.save()
    }
}
