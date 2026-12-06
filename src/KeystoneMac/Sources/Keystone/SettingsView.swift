import AppKit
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
            case .documents: DocumentsSettings()
            case .reminders: RemindersSettings()
            case .backupLock: BackupLockSettings()
            case .appearance: AppearanceSettings()
            }
        }
        .formStyle(.grouped)
        .lockable(model)
        .fitsContent()
        .frame(width: Layout.settingsWidth)
    }
}

/// The Settings tabs. Snapshot mode walks through every case.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general, accounts, documents, reminders, backupLock, appearance

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .general: "General"
        case .accounts: "Accounts"
        case .documents: "Documents"
        case .reminders: "Reminders & Calendar"
        case .backupLock: "Backup & Lock"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .accounts: "building.columns"
        case .documents: "doc.text"
        case .reminders: "bell.badge"
        case .backupLock: "lock.shield"
        case .appearance: "paintpalette"
        }
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var settings: [HouseholdSettings]
    @State private var language = AppLanguage.chosen

    var body: some View {
        Section {
            Picker("Language", selection: $language) {
                ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
            }
            .onChange(of: language) { AppLanguage.choose(language) }
            if !language.isShowing {
                LabeledContent("Keystone shows the new language after a restart.") {
                    Button("Restart Keystone") { model.relaunch() }
                }
            }
        } footer: {
            Text("Dates and amounts follow the language: 6. Dez. 2026 in German.")
                .font(.footnote).foregroundStyle(.secondary)
        }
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

/// Where documents are filed (S-011).
struct DocumentsSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        let folder = model.documentsRoot.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~")
        Section {
            LabeledContent("Documents Folder") {
                Text(folder)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            HStack {
                Button("Show in Finder") { model.openDocumentsFolder() }
                Button("Show Inbox") { model.showInboxInFinder() }
                    .help("The folder to save phone scans into. Keystone offers each new file for filing.")
                Spacer()
                if !(settings.first?.documentsFolder.isEmpty ?? true) {
                    Button("Use Default") { model.setDocumentsFolder(nil) }
                }
                Button("Choose…") { choose() }
            }
        } footer: {
            Text("Files are filed as Member/Year/Type/Date Title. Changing the folder doesn’t move files already filed. Scans your phone saves into its Inbox folder are offered for filing.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Use Folder")
        panel.directoryURL = model.documentsRoot
        if panel.runModal() == .OK, let url = panel.url { model.setDocumentsFolder(url) }
    }
}
