import AppKit
import SwiftUI

enum AppAppearance {
    static func nsAppearance(for mode: AppearanceMode) -> NSAppearance? {
        switch mode {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    static func apply(_ mode: AppearanceMode) {
        NSApp.appearance = nsAppearance(for: mode)
    }
}

struct SettingsView: View {
    let app: AppState

    private var selection: Binding<SettingsTab> {
        Binding(get: { app.settingsTab }, set: { app.settingsTab = $0 })
    }

    var body: some View {
        TabView(selection: selection) {
            GeneralSettingsView(app: app)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)

            AgentsSettingsView(app: app)
                .tabItem { Label("Agents", systemImage: "cpu") }
                .tag(SettingsTab.agents)

            PowerSettingsView(app: app)
                .tabItem { Label("Power", systemImage: "bolt") }
                .tag(SettingsTab.power)

            AppearanceSettingsView(app: app)
                .tabItem { Label("Appearance", systemImage: "paintbrush") }
                .tag(SettingsTab.appearance)

            AboutSettingsView(app: app)
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(SettingsTab.about)
        }
        .frame(width: 700, height: 600)
    }
}

/// Shared scaffolding so every tab has the same margins and scroll behavior.
struct SettingsPane<Content: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var content: Content
    @Environment(\.isSnapshotMode) private var isSnapshot

    var body: some View {
        if isSnapshot {
            stack
        } else {
            ScrollView(.vertical) { stack }
        }
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title.stillonLocalized).font(.system(size: 16, weight: .semibold))
                if let subtitle {
                    Text(subtitle.stillonLocalized)
                        .font(.stillonBody)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: title)
            CardSurface(padding: 14) {
                VStack(alignment: .leading, spacing: 12) { content }
            }
        }
    }
}

// MARK: - General

struct GeneralSettingsView: View {
    let app: AppState
    @Bindable var settings: SettingsStore
    @State private var launchError: String?
    @State private var needsRelaunch = false

    init(app: AppState) {
        self.app = app
        self.settings = app.settings
    }

    var body: some View {
        SettingsPane(title: "General",
                     subtitle: "Startup, protection behavior and notifications.") {
            SettingsGroup(title: "Startup") {
                Toggle(isOn: Binding(
                    get: { app.launchAtLogin.isEnabled },
                    set: { newValue in
                        let ok = app.launchAtLogin.set(newValue)
                        launchError = ok ? nil : app.launchAtLogin.lastError
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Launch at login").font(.stillonRow)
                        Text("StillOn lives in the menu bar and starts quietly.")
                            .font(.stillonCaption).foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.stillon)

                if let launchError {
                    Text(launchError)
                        .font(.stillonCaption)
                        .foregroundStyle(StatusTone.negative.color)
                }
            }

            SettingsGroup(title: "Notifications") {
                SettingsToggleRow(
                    title: "Notify me about protection",
                    subtitle: "Local notifications only. Nothing leaves this Mac.",
                    isOn: $settings.notificationsEnabled
                )
            }

            SettingsGroup(title: "Language") {
                Picker("Language", selection: Binding(
                    get: { settings.appLanguage },
                    set: { newValue in
                        settings.appLanguage = newValue
                        LanguageManager.apply(newValue)
                        needsRelaunch = true
                    }
                )) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title).tag(language)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Language")

                if needsRelaunch {
                    HStack(spacing: 8) {
                        Text("Relaunch StillOn to apply the language.")
                            .font(.stillonCaption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Relaunch") { LanguageManager.relaunch() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .tint(Theme.accent)
                    }
                } else {
                    Text("StillOn is available in English and Spanish.")
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Appearance

struct AppearanceSettingsView: View {
    let app: AppState
    @Bindable var settings: SettingsStore

    init(app: AppState) {
        self.app = app
        self.settings = app.settings
    }

    var body: some View {
        SettingsPane(title: "Appearance",
                     subtitle: "StillOn follows the system by default and adapts to Light and Dark Mode.") {
            SettingsGroup(title: "Theme") {
                Picker("Theme", selection: Binding(
                    get: { settings.appearance },
                    set: { newValue in
                        settings.appearance = newValue
                        AppAppearance.apply(newValue)
                    }
                )) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            SettingsGroup(title: "Menu bar") {
                Picker("Icon", selection: $settings.menuBarStyle) {
                    ForEach(MenuBarIconStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                HStack(spacing: 18) {
                    ForEach(MenuBarIconStyle.allCases) { style in
                        VStack(spacing: 6) {
                            MenuBarGlyphPreview(style: style, isActive: true)
                            Text(style.title)
                                .font(.system(size: 9.5))
                                .foregroundStyle(settings.menuBarStyle == style ? .primary : .tertiary)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)

                Text("The menu bar glyph is a template image, so macOS tints it correctly in every menu bar, including with Reduce Transparency.")
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SettingsGroup(title: "Agent details") {
                SettingsToggleRow(
                    title: "Show activity details",
                    subtitle: "Display hook evidence, estimated CPU activity and durations in the popover.",
                    isOn: $settings.showAgentActivity
                )
            }
        }
    }
}

private struct MenuBarGlyphPreview: View {
    let style: MenuBarIconStyle
    let isActive: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .frame(width: 42, height: 26)
            Image(nsImage: MenuBarIconFactory.image(style: style, isActive: isActive, limited: false))
                .renderingMode(.template)
                .foregroundStyle(.primary)
        }
    }
}

// MARK: - About

struct AboutSettingsView: View {
    let app: AppState
    @State private var copied = false
    @State private var showResetConfirmation = false

    var body: some View {
        SettingsPane(title: "About StillOn",
                     subtitle: "Close your Mac. Keep your AI working.") {
            VStack(alignment: .leading, spacing: 8) {
                Image("Wordmark")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: 46, alignment: .leading)
                    .accessibilityLabel("StillOn")
                Text("StillOn \(AppInfo.versionDisplay)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text("By".stillonLocalized)
                        .foregroundStyle(.secondary)
                    Link(AppInfo.authorName, destination: AppInfo.authorURL)
                        .help(AppInfo.authorURL.absoluteString)
                }
                .font(.system(size: 11.5, weight: .regular))
                HStack(spacing: 8) {
                    Link(destination: AppInfo.authorURL) {
                        Label("GitHub profile".stillonLocalized, systemImage: "person.crop.circle")
                    }
                    Link(destination: AppInfo.repositoryURL) {
                        Label("Source code".stillonLocalized, systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.top, 2)
                Text("Built for macOS 14 Sonoma or later, universal for Apple silicon and Intel.")
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            SettingsGroup(title: "Diagnostics") {
                HStack {
                    Text("Runtime").font(.stillonRow)
                    Spacer()
                    Text(app.powerManager.capability.statusLabel)
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Privileged channel").font(.stillonRow)
                    Spacer()
                    Text(app.powerManager.helper.channel?.displayName ?? "Not installed")
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Helper on disk").font(.stillonRow)
                    Spacer()
                    Text(app.powerManager.helper.helperInstalledOnDisk ? String(localized: "Yes") : String(localized: "No"))
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Agents watched").font(.stillonRow)
                    Spacer()
                    Text("\(app.monitor.summaries.filter(\.isEnabled).count)")
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                }

                Divider().opacity(0.5)

                DiagnosticLogView(log: app.diagnostics)

                HStack {
                    Button(copied ? String(localized: "Copied") : String(localized: "Copy diagnostics")) {
                        let text = app.diagnostics.exportText()
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Spacer()
                }
            }

            SettingsGroup(title: "Privacy") {
                Text("StillOn collects nothing. There is no analytics, no telemetry, no account and no network client in the app. It reads process names, CPU counters and the power state on this Mac, and stores its own settings in ~/Library/Application Support/StillOn.")
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SettingsGroup(title: "Licenses") {
                Text("StillOn is built entirely with Apple frameworks: SwiftUI, AppKit, IOKit, ServiceManagement and UserNotifications. SF Symbols are provided by Apple under the SF Symbols license. No third-party code is bundled.")
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SettingsGroup(title: "Reset") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Reset StillOn").font(.stillonRow)
                        Text("Removes preferences and the privileged helper. Agent hooks are left in place so you can remove them individually.")
                            .font(.stillonCaption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button("Reset…") { showResetConfirmation = true }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .alert("Reset StillOn?", isPresented: $showResetConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) {
                Task { await app.resetPermissionsAndSettings() }
            }
        } message: {
            Text("This restores normal sleep settings, removes the helper and clears all preferences. StillOn will show onboarding again.")
        }
    }
}

private struct DiagnosticLogView: View {
    let log: DiagnosticLog

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 3) {
                if log.entries.isEmpty {
                    Text("No events yet.")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.tertiary)
                } else {
                    ForEach(log.entries.suffix(40)) { entry in
                        HStack(alignment: .top, spacing: 6) {
                            Text(entry.date, format: .dateTime.hour().minute().second())
                                .foregroundStyle(.tertiary)
                            Text(entry.category)
                                .foregroundStyle(entry.level == .error ? StatusTone.negative.color :
                                                 entry.level == .warning ? StatusTone.attention.color : .secondary)
                            Text(entry.message)
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(size: 9.5, design: .monospaced))
                        .lineLimit(2)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        }
        .frame(height: 110)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.subtleFill)
        )
    }
}
