import SwiftData
import SwiftUI

/// The Settings window (Command-Comma). One tab per topic, each a grouped Form sized to its content.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .sheet(item: model.accountSheet(inSettings: true)) { _ in AccountSheet() }
        .noInitialFocus()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        Form {
            switch tab {
            case .general: GeneralSettings()
            case .accounts: AccountsSettings()
            case .appearance: AppearanceSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 520)
    }
}

/// The Settings tabs. Snapshot mode walks through every case.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general, accounts, appearance

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .general: "General"
        case .accounts: "Accounts"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .accounts: "building.columns"
        case .appearance: "paintpalette"
        }
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        Section {
            Picker("Financial Year Starts In", selection: startMonth) {
                ForEach(1...12, id: \.self) { month in
                    Text(Calendar.current.standaloneMonthSymbols[month - 1]).tag(month)
                }
            }
        } footer: {
            Text("Saving this year and the Year tab count from this month.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        Section {
            LabeledContent("Earlier Keystone") {
                Button("Import from Earlier Keystone…") { model.showImport = true }
            }
        } footer: {
            Text("Copies members, accounts and entries from the earlier version. Its data stays as it is.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var startMonth: Binding<Int> {
        Binding { settings.first?.financialYearStartMonth ?? 1 } set: {
            model.settings.financialYearStartMonth = $0
            model.save()
        }
    }
}
