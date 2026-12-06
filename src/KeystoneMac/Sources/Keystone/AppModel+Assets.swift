import Foundation
import SwiftData
import KeystoneKit

/// What the asset form holds while someone types (S-025).
struct AssetDraft: Equatable {
    struct UnitLine: Equatable, Identifiable {
        var id = UUID()
        var date = Date.now
        var unitsText = ""
    }

    var editing: PersistentIdentifier?
    var name = ""
    var kind: AssetKind = .shares
    var member: PersistentIdentifier?
    var institution = ""
    var symbol = ""
    /// A new value to record; empty records none.
    var valueText = ""
    var valueDate = Date.now
    var valueNote = ""
    var isSold = false
    var soldOn = Date.now
    var unitLines: [UnitLine] = []
    var notes = ""
    var showErrors = false

    var value: Decimal? { Money.parse(valueText) }
    var nameError: String? { name.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Enter a name.") : nil }
    var valueError: String? {
        if valueText.trimmingCharacters(in: .whitespaces).isEmpty {
            return editing == nil ? String(localized: "Enter what it is worth.") : nil
        }
        return (value ?? -1) >= 0 ? nil : String(localized: "Enter the value as a number.")
    }
    var unitsError: String? {
        unitLines.contains { Decimal(string: $0.unitsText.replacingOccurrences(of: "'", with: "")) == nil }
            ? String(localized: "Enter units as a number, negative for sold.") : nil
    }
    var isValid: Bool { nameError == nil && valueError == nil && (!kind.hasUnits || unitsError == nil) }

    init(kind: AssetKind = .shares) { self.kind = kind }

    init(asset: Asset) {
        editing = asset.persistentModelID
        name = asset.name
        kind = asset.kind
        member = asset.member?.persistentModelID
        institution = asset.institution
        symbol = asset.symbol
        isSold = asset.soldOn != nil
        soldOn = (asset.soldOn ?? .today).date()
        unitLines = asset.units.sorted { $0.date < $1.date }.map { UnitLine(date: $0.date.date(), unitsText: "\($0.units)") }
        notes = asset.notes
    }
}

extension AppModel {
    var assets: [Asset] { fetch(Asset.self).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) } }

    func asset(_ id: PersistentIdentifier?) -> Asset? { id.flatMap { context.model(for: $0) as? Asset } }

    func newAsset(kind: AssetKind = .shares) {
        closeForms()
        assetForm = AssetDraft(kind: kind)
        show(.assets)
    }

    func edit(_ asset: Asset) {
        closeForms()
        assetForm = AssetDraft(asset: asset)
    }

    @discardableResult
    func saveAssetForm() -> Asset? {
        guard var draft = assetForm else { return nil }
        guard draft.isValid else {
            draft.showErrors = true
            assetForm = draft
            return nil
        }
        let asset = asset(draft.editing) ?? {
            let created = Asset(name: "", kind: draft.kind)
            created.order = (assets.map(\.order).max() ?? -1) + 1
            context.insert(created)
            return created
        }()
        asset.name = draft.name.trimmingCharacters(in: .whitespaces)
        asset.kind = draft.kind
        asset.member = member(draft.member)
        asset.institution = draft.institution.trimmingCharacters(in: .whitespaces)
        asset.symbol = draft.kind.hasUnits ? draft.symbol.trimmingCharacters(in: .whitespaces).uppercased() : ""
        asset.soldOn = draft.isSold ? Day(draft.soldOn) : nil
        asset.notes = draft.notes
        if let value = draft.value { record(value, on: Day(draft.valueDate), note: draft.valueNote, for: asset) }
        // Units: the form's lines replace the stored ones.
        asset.units.forEach(context.delete)
        if draft.kind.hasUnits {
            for line in draft.unitLines {
                guard let units = Decimal(string: line.unitsText.replacingOccurrences(of: "'", with: "")) else { continue }
                let unit = AssetUnit(date: Day(line.date), units: units)
                context.insert(unit)
                unit.asset = asset
            }
        }
        save()
        show(.assets)
        highlighted = asset.persistentModelID
        assetForm = nil
        return asset
    }

    /// Records what an asset is worth on a day; one value per day, so a second one that day replaces the first.
    func record(_ value: Decimal, on day: Day, note: String = "", for asset: Asset) {
        if let same = asset.values.first(where: { $0.date == day }) {
            same.value = value
            same.note = note
            return
        }
        let entry = AssetValue(date: day, value: value)
        entry.note = note
        context.insert(entry)
        entry.asset = asset
    }

    func delete(_ value: AssetValue) {
        context.delete(value)
        save()
    }

    func delete(_ assets: [Asset]) {
        guard !assets.isEmpty else { return }
        // Values are read now: a deleted model can't be read when Undo runs.
        let copies = assets.map { a in
            let name = a.name, kind = a.kind, member = a.member, institution = a.institution, symbol = a.symbol
            let soldOn = a.soldOn, notes = a.notes, order = a.order, createdAt = a.createdAt
            let values = a.values.map { ($0.date, $0.value, $0.note) }
            let units = a.units.map { ($0.date, $0.units, $0.note) }
            return { (context: ModelContext) in
                let copy = Asset(name: name, kind: kind)
                copy.member = member; copy.institution = institution; copy.symbol = symbol; copy.soldOn = soldOn
                copy.notes = notes; copy.order = order; copy.createdAt = createdAt
                context.insert(copy)
                for v in values {
                    let value = AssetValue(date: v.0, value: v.1)
                    value.note = v.2
                    context.insert(value)
                    value.asset = copy
                }
                for u in units {
                    let unit = AssetUnit(date: u.0, units: u.1)
                    unit.note = u.2
                    context.insert(unit)
                    unit.asset = copy
                }
            }
        }
        if let editing = assetForm?.editing, assets.contains(where: { $0.persistentModelID == editing }) { assetForm = nil }
        assets.forEach(context.delete)
        save()
        let text = assets.count == 1 ? String(localized: "Deleted “\(assets[0].name)”") : String(localized: "Deleted \(assets.count) assets")
        registerUndo(String(localized: "Delete Asset"), notice: text) { model in
            copies.forEach { $0(model.context) }
            model.save()
            model.notice = nil
        }
    }

    /// Everything the household owns on a day, sold assets left out.
    func assetsWorth(on day: Day) -> Decimal { assets.reduce(0) { $0 + $1.value(on: day) } }
}

extension AssetKind {
    nonisolated var title: LocalizedStringResource {
        switch self {
        case .shares: "Shares"
        case .fund: "Fund"
        case .crypto: "Crypto"
        case .property: "Property"
        case .vehicle: "Vehicle"
        case .valuables: "Valuables"
        case .moneyLent: "Money Lent"
        case .other: "Other"
        }
    }

    nonisolated var symbol: String {
        switch self {
        case .shares: "chart.line.uptrend.xyaxis"
        case .fund: "chart.pie"
        case .crypto: "bitcoinsign.circle"
        case .property: "house"
        case .vehicle: "car"
        case .valuables: "sparkles"
        case .moneyLent: "hand.raised"
        case .other: "shippingbox"
        }
    }
}

extension AppModel {
    /// Net worth at each month end of the last two years and today (S-026).
    /// Whether there is anything to add up: an account, a pension account, an asset or a debt (S-056).
    var hasNetWorth: Bool {
        !accounts.isEmpty || !pensionAccounts.isEmpty || !assets.isEmpty || !debts.isEmpty
    }

    func netWorthSeries(today: Day = .today) -> [NetWorthPoint] {
        let ledger = ledger(today: today)
        let debts = debts.map { ($0.start, $0.plan) }
        let pensions = pensionAccounts.map { ($0.pillar, $0.figures) }
        let assets = assets
        return NetWorth.series(NetWorth.days(today: today),
                               cash: { day in ledger.accounts.reduce(0) { $0 + ledger.balance(of: $1, on: day) } },
                               retirement: { RetirementSavings.total(pensions, on: $0) },
                               assets: { day in assets.reduce(0) { $0 + $1.value(on: day) } },
                               // A debt counts from the day it was owed.
                               debts: { day in debts.reduce(0) { $0 + (day < $1.0 ? 0 : $1.1.owed(on: day)) } })
    }
}
