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
        get { defaults.bool(forKey: Keys.onboardingCompleted) }
        set { defaults.set(newValue, forKey: Keys.onboardingCompleted) }
    }

    var appLanguage: AppLanguage {
        get { AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .system }
        set { defaults.set(newValue.rawValue, forKey: Keys.language) }
    }

    var lastSeenVersion: String? {
        get { defaults.string(forKey: Keys.lastSeenVersion) }
        set { defaults.set(newValue, forKey: Keys.lastSeenVersion) }
    }

    var notificationsEnabled: Bool {
        get { defaults.bool(forKey: Keys.notificationsEnabled) }
        set { defaults.set(newValue, forKey: Keys.notificationsEnabled) }
    }

    var launchAtLogin: Bool {
        get { defaults.bool(forKey: Keys.launchAtLogin) }
        set { defaults.set(newValue, forKey: Keys.launchAtLogin) }
    }

    // MARK: Automation

    var timerMinutes: Int {
        get { defaults.integer(forKey: Keys.timerMinutes) }
        set { defaults.set(newValue, forKey: Keys.timerMinutes) }
    }

    /// Absolute end of the current timer session, persisted so a relaunch does
    /// not silently forget it.
    var timerDeadline: Date? {
        get { defaults.object(forKey: Keys.timerDeadline) as? Date }
        set { defaults.set(newValue, forKey: Keys.timerDeadline) }
    }

    /// Opt-in: end protection once every agent that was working has been
    /// quiet for `agentFinishGraceMinutes`.
    var stopWhenAgentsFinish: Bool {
        get { defaults.bool(forKey: Keys.stopWhenAgentsFinish) }
        set { defaults.set(newValue, forKey: Keys.stopWhenAgentsFinish) }
    }

    var agentFinishGraceMinutes: Int {
        get { min(max(defaults.integer(forKey: Keys.agentFinishGraceMinutes), 1), 60) }
        set { defaults.set(min(max(newValue, 1), 60), forKey: Keys.agentFinishGraceMinutes) }
    }

    // MARK: Power

    var allowOnBattery: Bool {
        get { defaults.bool(forKey: Keys.allowOnBattery) }
        set { defaults.set(newValue, forKey: Keys.allowOnBattery) }
    }

    var requirePowerAdapter: Bool {
        get { defaults.bool(forKey: Keys.requirePowerAdapter) }
        set { defaults.set(newValue, forKey: Keys.requirePowerAdapter) }
    }

    var batteryFloor: Int {
        get { defaults.integer(forKey: Keys.batteryFloor) }
        set { defaults.set(newValue, forKey: Keys.batteryFloor) }
    }

    /// Hard ceiling for a single protection session. `0` means unlimited.
    var maxProtectionMinutes: Int {
        get { defaults.integer(forKey: Keys.maxProtectionMinutes) }
        set { defaults.set(newValue, forKey: Keys.maxProtectionMinutes) }
    }

    /// The user has seen and accepted the explanation of the privileged helper.
    var closedLidConsentGiven: Bool {
        get { defaults.bool(forKey: Keys.closedLidConsent) }
        set { defaults.set(newValue, forKey: Keys.closedLidConsent) }
    }

    // MARK: Agents

    var enabledProviderKeys: [String] {
        get { defaults.stringArray(forKey: Keys.enabledProviders) ?? ProviderRegistry.builtins.map(\.key) }
        set { defaults.set(newValue, forKey: Keys.enabledProviders) }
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
            guard let data = defaults.data(forKey: Keys.customAgents) else { return [] }
            return (try? JSONDecoder().decode([CustomAgentDefinition].self, from: data)) ?? []
        }
        set {
            defaults.set((try? JSONEncoder().encode(newValue)) ?? Data(), forKey: Keys.customAgents)
        }
    }

    var installedHookKeys: [String] {
        get { defaults.stringArray(forKey: Keys.installedHooks) ?? [] }
        set { defaults.set(newValue, forKey: Keys.installedHooks) }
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
        get { AppearanceMode(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system }
        set { defaults.set(newValue.rawValue, forKey: Keys.appearance) }
    }

    var menuBarStyle: MenuBarIconStyle {
        get { MenuBarIconStyle(rawValue: defaults.string(forKey: Keys.menuBarStyle) ?? "") ?? .brand }
        set { defaults.set(newValue.rawValue, forKey: Keys.menuBarStyle) }
    }

    var showAgentActivity: Bool {
        get { defaults.bool(forKey: Keys.showActivity) }
        set { defaults.set(newValue, forKey: Keys.showActivity) }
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
