import AppKit
import Foundation

/// The language Keystone shows (S-055): the Mac's, English, or German (Switzerland). macOS reads an app's language
/// once at launch, so a change takes a restart.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, english = "en", german = "de-CH"
    var id: String { rawValue }

    /// Names stay in their own language, so whoever can't read the current one still finds theirs.
    var title: String {
        switch self {
        case .system: String(localized: "Same as the Mac")
        case .english: "English"
        case .german: "Deutsch (Schweiz)"
        }
    }

    private static let key = "AppleLanguages"

    /// What this app was set to, not the Mac's list (that one comes through when nothing is set here).
    static var chosen: AppLanguage {
        let own = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[key] as? [String]
        return own?.first.flatMap(AppLanguage.init(rawValue:)) ?? .system
    }

    /// The language the running app shows.
    static var running: String { Bundle.main.preferredLocalizations.first ?? "en" }

    /// Sets the language, and this app's locale with it: dates, month names and numbers follow `Locale.current`,
    /// which otherwise keeps the Mac's language. The region (Switzerland, usually) stays the Mac's.
    static func choose(_ language: AppLanguage) {
        let defaults = UserDefaults.standard
        guard language != .system else {
            defaults.removeObject(forKey: key)
            defaults.removeObject(forKey: "AppleLocale")
            return
        }
        let region = Locale.current.region?.identifier ?? "CH"
        defaults.set([language.rawValue], forKey: key)
        defaults.set("\(language == .german ? "de" : "en")_\(region)", forKey: "AppleLocale")
    }

    /// Whether the running app already shows this choice.
    var isShowing: Bool {
        switch self {
        case .system:
            let mac = Locale.preferredLanguages.first.map { Locale(identifier: $0).language.languageCode?.identifier ?? "en" } ?? "en"
            return Self.running == (mac == "de" ? "de" : "en")
        case .english: return Self.running == "en"
        case .german: return Self.running == "de"
        }
    }
}

extension AppModel {
    /// Starts a new Keystone and quits this one, keeping the environment (a test store stays a test store).
    func relaunch() {
        saveNotesNow()
        save()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.environment = ProcessInfo.processInfo.environment
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }
}
