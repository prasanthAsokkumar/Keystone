import AppKit
import KeystoneKit
import SwiftData
import SwiftUI

/// The Settings window (Command-Comma). One tab per topic, each a grouped Form sized to its content.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tabs = model.settingsTabs
        TabView(selection: Binding { tabs.contains(model.settingsTab) ? model.settingsTab : tabs[0] } set: { model.settingsTab = $0 }) {
            ForEach(tabs) { tab in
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
            case .access: AccessSettings()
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
    case general, accounts, documents, reminders, backupLock, access, appearance

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .general: "General"
        case .accounts: "Accounts"
        case .documents: "Documents & AI"
        case .reminders: "Reminders & Calendar"
        case .backupLock: "Backup & Lock"
        case .access: "People & Phones"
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
        case .access: "person.badge.key"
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
    /// A switch that waits for what to do with the files (S-057, S-069).
    @State private var pending: AppModel.FolderQuestion?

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
                        .disabled(model.folderProgress != nil)
                }
                Button("Choose…") { choose() }
                    .disabled(model.folderProgress != nil)
            }
            if let progress = model.folderProgress {
                HStack(spacing: Space.md) {
                    ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1))) {
                        Text("Files copied: \(progress.done) of \(progress.total)").monospacedDigit()
                    }
                    Button("Stop") { model.folderProgress?.isStopping = true }
                        .disabled(progress.isStopping)
                        .help("Keep the old documents folder")
                }
            } else if let result = model.folderResult {
                Label(result.text, systemImage: result.isProblem ? "exclamationmark.triangle" : "checkmark.circle")
                    .foregroundStyle(result.isProblem ? Tone.warning : Tone.income)
            }
        } footer: {
            Text("Files are filed as Member/Year/Type/Date Title. When you choose another folder, Keystone asks whether to move or copy the files. Scans your phone saves into its Inbox folder are offered for filing: after a change, point the phone to the new one.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        LocalAISection()
        .alert("Use This Folder?", isPresented: Binding { pending != nil } set: { if !$0 { pending = nil } }, presenting: pending) { question in
            if question.hasFiles {
                Button("Move Files") { Task { await model.changeDocumentsFolder(to: question.url, files: .move) } }
                Button("Copy Files") { Task { await model.changeDocumentsFolder(to: question.url, files: .copy) } }
                Button("Leave Files") { switchOnly(to: question.url) }
            } else {
                Button("Use Folder") { switchOnly(to: question.url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { question in
            Text(message(question))
        }
    }

    /// Asks when there are files to bring along or papers the new folder lacks; otherwise switches at once.
    private func use(_ url: URL?) {
        if let question = model.folderQuestion(for: url) { pending = question } else { switchOnly(to: url) }
    }

    private func switchOnly(to url: URL?) {
        model.folderResult = nil
        model.setDocumentsFolder(url)
    }

    private func message(_ question: AppModel.FolderQuestion) -> String {
        let change = question.change
        guard question.hasFiles else {
            return String(localized: "\(change.missing) of \(change.filed) filed papers aren’t in this folder, and Keystone can’t find them in the old one either. They won’t open until their files are there.")
        }
        let files = String(localized: "Filed papers in the old folder: \(question.papers). Scans, deleted papers and backups: \(question.others).")
        let choice = String(localized: "Move takes them to the new folder. Copy also keeps them in the old one.")
        let leave = change.losesFiles
            ? String(localized: "If you leave them, \(change.missing) of \(change.filed) filed papers won’t open from Keystone.")
            : String(localized: "Every filed paper is in the new folder already, so you can also leave them.")
        return [files, choice, leave].joined(separator: "\n\n")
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
