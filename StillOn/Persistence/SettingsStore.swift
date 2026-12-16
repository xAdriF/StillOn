import Foundation
import Observation

/// Persisted user preferences. Backed by `UserDefaults` so that every value is
/// inspectable and removable with `defaults delete com.stillon.StillOn`.
@MainActor
@Observable
final class SettingsStore {
    enum Keys {
        static let onboardingCompleted = "onboarding.completed"
        static let timerMinutes = "timer.minutes"
        static let timerDeadline = "timer.deadline"
        static let allowOnBattery = "power.allowOnBattery"
        static let requirePowerAdapter = "power.requireAdapter"
        static let batteryFloor = "power.batteryFloor"
        static let maxProtectionMinutes = "power.maxProtectionMinutes"
        static let notificationsEnabled = "notifications.enabled"
        static let launchAtLogin = "general.launchAtLogin"
        static let enabledProviders = "agents.enabled"
        static let customAgents = "agents.custom"
        static let appearance = "appearance.mode"
        static let menuBarStyle = "appearance.menuBarStyle"
        static let showActivity = "appearance.showActivity"
        static let closedLidConsent = "power.closedLidConsent"
        static let installedHooks = "agents.installedHooks"
        static let lastSeenVersion = "general.lastSeenVersion"
        static let language = "general.language"
        static let stopWhenAgentsFinish = "automation.stopWhenAgentsFinish"
        static let agentFinishGraceMinutes = "automation.agentFinishGraceMinutes"
    }

    private let defaults: UserDefaults

    /// Every property is computed over `UserDefaults`, which Observation cannot
    /// see. Reads go through this counter and writes bump it, so SwiftUI redraws.
    private var revision = 0

    private var observed: UserDefaults {
        _ = revision
        return defaults
    }

    private func write(_ value: Any?, forKey key: String) {
        defaults.set(value, forKey: key)
        revision += 1
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Keys.timerMinutes: 60,
            Keys.allowOnBattery: true,
            Keys.requirePowerAdapter: false,
            Keys.batteryFloor: 20,
            Keys.maxProtectionMinutes: 240,
            Keys.notificationsEnabled: true,
            Keys.launchAtLogin: false,
            Keys.enabledProviders: ProviderRegistry.builtins.map(\.key),
            Keys.appearance: AppearanceMode.system.rawValue,
            Keys.menuBarStyle: MenuBarIconStyle.brand.rawValue,
            Keys.showActivity: true,
            Keys.closedLidConsent: false,
            Keys.onboardingCompleted: false,
            Keys.stopWhenAgentsFinish: false,
            Keys.agentFinishGraceMinutes: 5
        ])
    }

    // MARK: Onboarding & general

    var hasCompletedOnboarding: Bool {
        get { observed.bool(forKey: Keys.onboardingCompleted) }
        set { write(newValue, forKey: Keys.onboardingCompleted) }
    }

    var appLanguage: AppLanguage {
        get { AppLanguage(rawValue: observed.string(forKey: Keys.language) ?? "") ?? .system }
        set { write(newValue.rawValue, forKey: Keys.language) }
    }

    var lastSeenVersion: String? {
        get { observed.string(forKey: Keys.lastSeenVersion) }
        set { write(newValue, forKey: Keys.lastSeenVersion) }
    }

    var notificationsEnabled: Bool {
        get { observed.bool(forKey: Keys.notificationsEnabled) }
        set { write(newValue, forKey: Keys.notificationsEnabled) }
    }

    var launchAtLogin: Bool {
        get { observed.bool(forKey: Keys.launchAtLogin) }
        set { write(newValue, forKey: Keys.launchAtLogin) }
    }

    // MARK: Automation

    var timerMinutes: Int {
        get { observed.integer(forKey: Keys.timerMinutes) }
        set { write(newValue, forKey: Keys.timerMinutes) }
    }

    /// Absolute end of the current timer session, persisted so a relaunch does
    /// not silently forget it.
    var timerDeadline: Date? {
        get { observed.object(forKey: Keys.timerDeadline) as? Date }
        set { write(newValue, forKey: Keys.timerDeadline) }
    }

    /// Opt-in: end protection once every agent that was working has been
    /// quiet for `agentFinishGraceMinutes`.
    var stopWhenAgentsFinish: Bool {
        get { observed.bool(forKey: Keys.stopWhenAgentsFinish) }
        set { write(newValue, forKey: Keys.stopWhenAgentsFinish) }
    }

    var agentFinishGraceMinutes: Int {
        get { min(max(observed.integer(forKey: Keys.agentFinishGraceMinutes), 1), 60) }
        set { write(min(max(newValue, 1), 60), forKey: Keys.agentFinishGraceMinutes) }
    }

    // MARK: Power

    var allowOnBattery: Bool {
        get { observed.bool(forKey: Keys.allowOnBattery) }
        set { write(newValue, forKey: Keys.allowOnBattery) }
    }

    var requirePowerAdapter: Bool {
        get { observed.bool(forKey: Keys.requirePowerAdapter) }
        set { write(newValue, forKey: Keys.requirePowerAdapter) }
    }

    var batteryFloor: Int {
        get { observed.integer(forKey: Keys.batteryFloor) }
        set { write(newValue, forKey: Keys.batteryFloor) }
    }

    /// Hard ceiling for a single protection session. `0` means unlimited.
    var maxProtectionMinutes: Int {
        get { observed.integer(forKey: Keys.maxProtectionMinutes) }
        set { write(newValue, forKey: Keys.maxProtectionMinutes) }
    }

    /// The user has seen and accepted the explanation of the privileged helper.
    var closedLidConsentGiven: Bool {
        get { observed.bool(forKey: Keys.closedLidConsent) }
        set { write(newValue, forKey: Keys.closedLidConsent) }
    }

    // MARK: Agents

    var enabledProviderKeys: [String] {
        get { observed.stringArray(forKey: Keys.enabledProviders) ?? ProviderRegistry.builtins.map(\.key) }
        set { write(newValue, forKey: Keys.enabledProviders) }
    }

    func isProviderEnabled(_ id: AgentProviderID) -> Bool {
        enabledProviderKeys.contains(id.key)
    }

    func setProvider(_ id: AgentProviderID, enabled: Bool) {
        var keys = enabledProviderKeys
        if enabled {
            if !keys.contains(id.key) { keys.append(id.key) }
        } else {
            keys.removeAll { $0 == id.key }
        }
        enabledProviderKeys = keys
    }

    var customAgents: [CustomAgentDefinition] {
        get {
            guard let data = observed.data(forKey: Keys.customAgents) else { return [] }
            return (try? JSONDecoder().decode([CustomAgentDefinition].self, from: data)) ?? []
        }
        set {
            write((try? JSONEncoder().encode(newValue)) ?? Data(), forKey: Keys.customAgents)
        }
    }

    var installedHookKeys: [String] {
        get { observed.stringArray(forKey: Keys.installedHooks) ?? [] }
        set { write(newValue, forKey: Keys.installedHooks) }
    }

    func markHookInstalled(_ id: AgentProviderID, installed: Bool) {
        var keys = installedHookKeys
        keys.removeAll { $0 == id.key }
        if installed { keys.append(id.key) }
        installedHookKeys = keys
    }

    func hasInstalledHook(_ id: AgentProviderID) -> Bool {
        installedHookKeys.contains(id.key)
    }

    // MARK: Appearance

    var appearance: AppearanceMode {
        get { AppearanceMode(rawValue: observed.string(forKey: Keys.appearance) ?? "") ?? .system }
        set { write(newValue.rawValue, forKey: Keys.appearance) }
    }

    var menuBarStyle: MenuBarIconStyle {
        get { MenuBarIconStyle(rawValue: observed.string(forKey: Keys.menuBarStyle) ?? "") ?? .brand }
        set { write(newValue.rawValue, forKey: Keys.menuBarStyle) }
    }

    var showAgentActivity: Bool {
        get { observed.bool(forKey: Keys.showActivity) }
        set { write(newValue, forKey: Keys.showActivity) }
    }

    // MARK: Reset

    /// Restores the power section only, leaving agent integrations intact.
    func restorePowerDefaults() {
        allowOnBattery = true
        requirePowerAdapter = false
        batteryFloor = 20
        maxProtectionMinutes = 240
    }

    func resetAll() {
        for key in [Keys.onboardingCompleted,
                    Keys.timerMinutes, Keys.allowOnBattery,
                    Keys.requirePowerAdapter, Keys.batteryFloor, Keys.maxProtectionMinutes,
                    Keys.notificationsEnabled, Keys.launchAtLogin, Keys.enabledProviders,
                    Keys.customAgents, Keys.appearance, Keys.menuBarStyle, Keys.showActivity,
                    Keys.closedLidConsent, Keys.installedHooks, Keys.lastSeenVersion,
                    Keys.stopWhenAgentsFinish, Keys.agentFinishGraceMinutes] {
            defaults.removeObject(forKey: key)
        }
        revision += 1
    }
}

enum AppearanceMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }
}

enum MenuBarIconStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case brand
    case compact

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brand: String(localized: "Infinity")
        case .compact: String(localized: "Compact")
        }
    }
}

/// Timer-mode presets required by the product brief.
enum ProtectionTimerPreset: Int, CaseIterable, Identifiable, Sendable {
    case fifteenMinutes = 15
    case thirtyMinutes = 30
    case fortyFiveMinutes = 45
    case oneHour = 60
    case ninetyMinutes = 90
    case twoHours = 120
    case fourHours = 240

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .fifteenMinutes: String(localized: "15 minutes")
        case .thirtyMinutes: String(localized: "30 minutes")
        case .fortyFiveMinutes: String(localized: "45 minutes")
        case .oneHour: String(localized: "1 hour")
        case .ninetyMinutes: String(localized: "1 hour 30 minutes")
        case .twoHours: String(localized: "2 hours")
        case .fourHours: String(localized: "4 hours")
        }
    }
}
