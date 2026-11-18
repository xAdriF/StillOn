import AppKit
import Foundation

/// Language preference. The app ships with English and Spanish; "System"
/// follows macOS. Changing the language writes `AppleLanguages` into StillOn's
/// own preferences and relaunches, which is how Foundation resolves the bundle
/// localization.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case english
    case spanish

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .english: "English"
        case .spanish: "Español"
        }
    }

    var languageCode: String? {
        switch self {
        case .system: nil
        case .english: "en"
        case .spanish: "es"
        }
    }
}

enum LanguageManager {
    static let preferenceKey = "general.language"

    static func stored(in defaults: UserDefaults) -> AppLanguage {
        AppLanguage(rawValue: defaults.string(forKey: preferenceKey) ?? "") ?? .system
    }

    /// Writes the override used by Foundation at the next launch.
    static func apply(_ language: AppLanguage) {
        let defaults = UserDefaults.standard
        if let code = language.languageCode {
            defaults.set([code], forKey: "AppleLanguages")
        } else {
            defaults.removeObject(forKey: "AppleLanguages")
        }
    }

    /// Reopens the app after the current instance has released its power state.
    static func relaunch() {
        let bundlePath = Bundle.main.bundleURL.path
        let quoted = "'" + bundlePath.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1; /usr/bin/open -n \(quoted)"]
        try? process.run()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            (NSApp.delegate as? AppDelegate)?.quitCleanly()
        }
    }
}
