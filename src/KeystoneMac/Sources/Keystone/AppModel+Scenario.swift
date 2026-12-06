import Foundation
import KeystoneKit

/// What-if scenarios (S-059): changes tried against the real entries, kept in settings until cleared.
extension AppModel {
    var scenarioChanges: [ScenarioChange] {
        get { (try? JSONDecoder().decode([ScenarioChange].self, from: Data(settings.scenario.utf8))) ?? [] }
        set {
            settings.scenario = newValue.isEmpty ? "" : (try? JSONEncoder().encode(newValue)).map { String(decoding: $0, as: UTF8.self) } ?? ""
            save()
        }
    }

    func addScenarioChange(_ change: ScenarioChange) {
        guard change.isComplete else { return }
        scenarioChanges.append(change)
    }

    func removeScenarioChange(_ id: UUID) {
        let before = scenarioChanges
        guard let gone = before.first(where: { $0.id == id }) else { return }
        scenarioChanges = before.filter { $0.id != id }
        registerUndo(String(localized: "Remove Change"), notice: String(localized: "Removed “\(describe(gone))”.")) { model in
            model.scenarioChanges = before
        }
    }

    func clearScenario() {
        let before = scenarioChanges
        guard !before.isEmpty else { return }
        scenarioChanges = []
        registerUndo(String(localized: "Clear Changes"), notice: String(localized: "Cleared the what-if changes.")) { model in
            model.scenarioChanges = before
        }
    }

    /// The repeating entries a change can apply to, by name.
    var scenarioEntries: [Entry] {
        fetch(Entry.self).filter { $0.kind != .transfer && $0.recurrence.isRecurring && ($0.endDate ?? .today) >= .today }
            .sorted { $0.summary.localizedStandardCompare($1.summary) == .orderedAscending }
    }

    /// "Salary Anna at 80% from 1 Jan 2027", in the list of changes.
    func describe(_ change: ScenarioChange) -> String {
        let entry = change.entryKey.flatMap { key in fetch(Entry.self).first { $0.uuid.uuidString == key } }
        let name = entry?.summary ?? String(localized: "A deleted entry")
        let from = Formats.date(change.from)
        let what = change.description.isEmpty
            ? (change.isIncome ? String(localized: "Income") : String(localized: "Expense")) : change.description
        let amount = Money.exact(change.amount)
        return switch change.kind {
        case .share: String(localized: "\(name) at \(change.percent.formatted())% from \(from)")
        case .stop: String(localized: "\(name) stops from \(from)")
        case .addMonthly: String(localized: "\(what): \(amount) a month from \(from)")
        case .addOnce: String(localized: "\(what): \(amount) once on \(from)")
        }
    }
}
