import AppKit
import KeystoneKit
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
        case .documents: "Documents & AI"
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
    /// A switch that would leave filed papers behind waits here for a yes (S-057).
    @State private var pending: PendingFolder?

    private struct PendingFolder {
        let url: URL?
        let change: DocumentsFolderChange
    }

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
                    Button("Use Default") { use(nil) }
                }
                Button("Choose…") { choose() }
            }
        } footer: {
            Text("Files are filed as Member/Year/Type/Date Title. Changing the folder doesn’t move files already filed. Scans your phone saves into its Inbox folder are offered for filing.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        LocalAISection()
        .alert("Use This Folder?", isPresented: Binding { pending != nil } set: { if !$0 { pending = nil } }, presenting: pending) { folder in
            Button("Use Folder") { model.setDocumentsFolder(folder.url) }
            Button("Cancel", role: .cancel) {}
        } message: { folder in
            Text(missingMessage(folder.change))
        }
    }

    /// Switches at once when every filed paper is in the new folder; otherwise asks, because those papers won't open.
    private func use(_ url: URL?) {
        let change = model.documentsFolderChange(to: url)
        if change.losesFiles { pending = PendingFolder(url: url, change: change) } else { model.setDocumentsFolder(url) }
    }

    private func missingMessage(_ change: DocumentsFolderChange) -> String {
        change.missing == change.filed
            ? String(localized: "None of the \(change.filed) filed papers are in this folder, so they won’t open from Keystone. Nothing is moved: to keep them, move the documents folder there in Finder first.")
            : String(localized: "\(change.missing) of \(change.filed) filed papers aren’t in this folder, so they won’t open from Keystone. Nothing is moved: to keep them, move them there in Finder first.")
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Use Folder")
        panel.directoryURL = model.documentsRoot
        if panel.runModal() == .OK, let url = panel.url { use(url) }
    }
}

/// Settings ▸ Documents & AI: the local model that reads papers (S-060). Off by default; papers never leave the Mac.
struct LocalAISection: View {
    @Environment(AppModel.self) private var model
    @Query private var settings: [HouseholdSettings]
    @State private var status: Status = .unknown

    enum Status: Equatable {
        case unknown, checking, ready([String]), failed(String)
    }

    var body: some View {
        let on = settings.first?.aiOn ?? false
        Section {
            Toggle("Read Papers with the Local AI", isOn: Binding { on } set: {
                model.settings.aiOn = $0
                model.save()
                if $0 { check() }
            })
            if on {
                LabeledContent("Model") {
                    HStack(spacing: Space.sm) {
                        TextField("Model", text: Binding { settings.first?.aiModel ?? "" } set: {
                            model.settings.aiModel = $0
                            model.save()
                        })
                        .labelsHidden()
                        .frame(width: Layout.popoverWidth / 2)
                        Button("Check") { check() }
                    }
                }
                statusLine
            }
        } header: {
            Text("Local AI")
        } footer: {
            Text("Ollama reads new papers on this Mac and fills in their forms; papers never leave it. Install the Ollama app and run “ollama pull qwen2.5vl:7b” once.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .task(id: on) { if on, status == .unknown { check() } }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch status {
        case .unknown: EmptyView()
        case .checking:
            LabeledContent("Ollama") { ProgressView().controlSize(.small) }
        case .ready(let models):
            let wanted = settings.first?.aiModel ?? ""
            if models.contains(wanted) {
                LabeledContent("Ollama") { Label("Ready", systemImage: "checkmark.circle").foregroundStyle(Tone.income) }
            } else {
                LabeledContent("Ollama") {
                    Label("“\(wanted)” isn’t installed", systemImage: "exclamationmark.triangle").foregroundStyle(Tone.warning)
                }
            }
        case .failed(let message):
            Text(message).font(.callout).foregroundStyle(Tone.warning)
        }
    }

    private func check() {
        status = .checking
        Task {
            do { status = .ready(try await model.installedModels()) }
            catch { status = .failed(AppModel.aiProblem(error)) }
        }
    }
}
