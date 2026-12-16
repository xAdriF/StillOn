import SwiftUI

/// The menu bar popover. 360 points wide, dense but calm, fully native.
struct PopoverView: View {
    let app: AppState
    @Bindable var settings: SettingsStore
    let onOpenSettings: (SettingsTab) -> Void
    let onQuit: () -> Void
    let onOpenLink: (URL) -> Void

    @State private var customTimerVisible = false
    @State private var customMinutes = "45"
    @FocusState private var customTimerFocused: Bool

    init(app: AppState,
         onOpenSettings: @escaping (SettingsTab) -> Void,
         onQuit: @escaping () -> Void,
         onOpenLink: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }) {
        self.app = app
        self.settings = app.settings
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
        self.onOpenLink = onOpenLink
    }

    private var snapshot: ProtectionSnapshot { app.powerManager.snapshot }

    /// The switch follows the user's latest request while the operation is in
    /// flight; rapid taps update the request instead of stacking operations.
    private var protectionBinding: Binding<Bool> {
        Binding(
            get: {
                if let requested = app.automation.requestedProtection { return requested }
                return snapshot.isProtecting || snapshot.state == .activating
            },
            set: { app.setProtection($0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.sectionSpacing) {
            header
            mainControl
            if customTimerVisible {
                customTimerCard
            } else if let blocked = app.protectionBlockedBanner {
                protectionBlockedBanner(blocked)
            } else if snapshot.state == .attentionRequired, snapshot.lidSleepDisabled {
                restoreBanner
            } else if shouldShowClosedLidBanner {
                closedLidBanner
            }
            agentsSection
            powerSafety
            footer
        }
        .padding(Theme.padding)
        .frame(width: Theme.popoverWidth)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Image("AppMark")
                .resizable()
                .interpolation(.high)
                .frame(width: 30, height: 30)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("StillOn").font(.stillonWordmark)
                Text("Your AI keeps working.")
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            StatusPill(text: snapshot.state.title, tone: app.statusTone)
                .accessibilityLabel("Protection status: \(snapshot.state.title)")
        }
    }

    // MARK: - Main control

    private var mainControl: some View {
        CardSurface(padding: 12) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Keep Mac Awake").font(.stillonTitle)
                        Text(app.mainControlSubtitle)
                            .font(.stillonBody)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            // Fixed height: the subtitle alternates between one
                            // and two lines while protection changes state.
                            .frame(height: 31, alignment: .topLeading)
                            .padding(.trailing, 4)
                            .help(app.mainControlSubtitle)
                    }
                    Spacer(minLength: 0)
                    SwitchControl(isOn: protectionBinding,
                                  size: .large,
                                  label: String(localized: "Keep Mac Awake"))
                        .fixedSize()
                        .id("main-protection-switch")
                }

                Divider().opacity(0.5)

                HStack(spacing: 10) {
                    if app.powerManager.capability.isReady || !app.powerManager.capability.canInstall {
                        InlineBadge(text: app.closedLidBadge.text,
                                    symbol: closedLidSymbol,
                                    tone: app.closedLidBadge.tone)
                        Text("·").font(.stillonCaption).foregroundStyle(.quaternary)
                    }
                    InlineBadge(text: app.idleBadge.text,
                                symbol: "bolt.fill",
                                tone: app.idleBadge.tone)
                    Spacer(minLength: 4)
                    timerMenu
                }
            }
        }
    }

    private var customTimerValue: Int? {
        guard let value = Int(customMinutes.trimmingCharacters(in: .whitespaces)) else { return nil }
        return (1...1_440).contains(value) ? value : nil
    }

    private var customTimerCard: some View {
        CardSurface(padding: 11) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "timer")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.accent)
                    Text("Keep awake for")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer(minLength: 4)
                    TextField("45", text: $customMinutes)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 48)
                        .focused($customTimerFocused)
                        .onSubmit(startCustomTimer)
                    Text("min").font(.stillonCaption).foregroundStyle(.secondary)
                    Button("Start", action: startCustomTimer)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(Theme.accent)
                        .disabled(customTimerValue == nil)
                    Button {
                        customTimerVisible = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Cancel custom timer")
                }

                HStack(spacing: 6) {
                    ForEach([15, 30, 60, 120], id: \.self) { minutes in
                        Button("\(minutes) m") {
                            customMinutes = String(minutes)
                            startCustomTimer()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.subtleFill))
                    }
                    Spacer()
                    Text("1–1440 min")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func startCustomTimer() {
        guard let minutes = customTimerValue else { return }
        customTimerVisible = false
        Task { await app.startTimer(minutes: minutes) }
    }

    private var closedLidSymbol: String {
        switch app.powerManager.capability {
        case .ready: "laptopcomputer.and.arrow.down"
        case .needsInstall: "exclamationmark.triangle"
        case .unavailable, .failed: "xmark.circle"
        }
    }

    private var timerMenu: some View {
        Menu {
            ForEach(ProtectionTimerPreset.allCases) { preset in
                Button(preset.title) {
                    Task { await app.startTimer(preset) }
                }
            }
            Divider()
            Button("Custom Length…") {
                customTimerVisible = true
                customTimerFocused = true
            }
            if app.automation.isTimerActive {
                Divider()
                Button("No limit") {
                    app.automation.clearTimer()
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "timer")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(timerLabel)
                    .font(.system(size: 10, weight: .medium))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 7, weight: .bold))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(Theme.subtleFill))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(timerLabel)
    }

    private var timerLabel: String {
        if let deadline = app.automation.timerDeadline {
            return String(localized: "ends \(DurationFormatter.countdown(to: deadline))")
        }
        return String(localized: "No limit")
    }

    // MARK: - Protection blocked banner

    /// Shown when the user tries to start protection but a safety limit blocks
    /// it, so the switch never appears to "do nothing".
    private func protectionBlockedBanner(_ info: (title: String, message: String, showsSettings: Bool)) -> some View {
        CardSurface(padding: 11) {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(StatusTone.attention.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(info.title)
                        .font(.system(size: 11.5, weight: .medium))
                    Text(info.message)
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if info.showsSettings {
                    Button("Settings") { onOpenSettings(.power) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .accessibilityLabel("Open power settings")
                }
            }
        }
    }

    // MARK: - Closed-lid setup banner

    private var shouldShowClosedLidBanner: Bool {
        guard !snapshot.isProtecting else { return false }
        return switch app.powerManager.capability {
        case .needsInstall, .failed: true
        case .unavailable, .ready: false
        }
    }

    private var restoreBanner: some View {
        CardSurface(padding: 11) {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(StatusTone.negative.color)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Closed-lid protection is still on").font(.system(size: 11.5, weight: .medium))
                    Text("Restore normal sleep settings now.")
                        .font(.stillonCaption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button("Restore") {
                    Task { await app.restoreSleepSetting() }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private var closedLidBanner: some View {
        CardSurface(padding: 11) {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: "laptopcomputer.trianglebadge.exclamationmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(StatusTone.attention.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.powerManager.capability == .needsInstall
                         ? String(localized: "Closed-lid protection isn't set up")
                         : String(localized: "Closed-lid support is unavailable"))
                        .font(.system(size: 11.5, weight: .medium))
                    Text(app.powerManager.capability.canInstall
                         ? String(localized: "One-time administrator approval.")
                         : String(localized: "This Mac cannot hold the closed-lid setting."))
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if app.powerManager.capability == .needsInstall {
                    Button("Set Up") { onOpenSettings(.power) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Agents

    /// Only agents that are actually executing a task right now.
    private var runningAgents: [AgentSummary] {
        app.monitor.summaries.filter { $0.isEnabled && $0.state.requiresProtection }
    }

    /// The busiest one, so a single row always represents "what is working".
    private var primaryAgent: AgentSummary? {
        runningAgents.max { lhs, rhs in
            if lhs.activity != rhs.activity { return lhs.activity < rhs.activity }
            return (lhs.startedAt ?? .distantPast) < (rhs.startedAt ?? .distantPast)
        }
    }

    private var agentsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionLabel(title: "AI Agent",
                         trailing: runningAgents.count > 1
                            ? String(localized: "\(runningAgents.count) working")
                            : nil)

            CardSurface(padding: 0) {
                if let agent = primaryAgent {
                    AgentRowView(agent: agent,
                                 protectionState: snapshot.state,
                                 showActivity: settings.showAgentActivity)
                        .equatable()
                } else if app.monitor.summaries.contains(where: \.isEnabled) {
                    noAgentRunning
                } else {
                    noAgentsEnabled
                }
            }
        }
    }

    /// Same height as an agent row, so the popover never resizes when a task
    /// starts or stops.
    private var noAgentRunning: some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.subtleFill)
                .frame(width: 26, height: 26)
                .overlay(
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                )
            VStack(alignment: .leading, spacing: 1) {
                Text("No AI agent is working").font(.stillonRow)
                Text("It appears here while it runs.")
                    .font(.stillonCaption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
    }

    private var noAgentsEnabled: some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.subtleFill)
                .frame(width: 26, height: 26)
                .overlay(
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                )
            VStack(alignment: .leading, spacing: 1) {
                Text("No agents enabled").font(.stillonRow)
                Text("Turn on integrations in Settings ▸ Agents.")
                    .font(.stillonCaption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Open") { onOpenSettings(.agents) }
                .buttonStyle(.borderless)
                .font(.stillonCaption)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
    }

    // MARK: - Power & safety

    private var powerSafety: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: batterySymbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(app.powerSource.status.isOnAC ? Theme.accent : .secondary)
                Text(app.batteryLine)
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                Spacer()
                if let deadline = snapshot.autoReleaseAt {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text("ends \(DurationFormatter.countdown(to: deadline))")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                } else if snapshot.isProtecting {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(DurationFormatter.clock(snapshot.duration))
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Protected for \(DurationFormatter.short(snapshot.duration))")
                    }
                }
            }

            // Fixed-height flowing area: the note and warnings appear when
            // protection turns on, and reserving the space keeps the popover
            // from resizing. Empty space stays at the bottom, never between rows.
            VStack(alignment: .leading, spacing: 3) {
                if let note = app.protectionNote {
                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.tertiary)
                        Text(note)
                            .font(.stillonCaption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
                ForEach(Array(app.safetyWarnings.prefix(2).enumerated()), id: \.offset) { _, warning in
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 8.5))
                            .foregroundStyle(StatusTone.attention.color)
                        Text(warning)
                            .font(.stillonCaption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(height: 48, alignment: .topLeading)
        }
        .padding(.horizontal, 2)
    }

    private var batterySymbol: String {
        let status = app.powerSource.status
        guard status.hasBattery else { return "powerplug" }
        if status.isCharging { return "battery.100.bolt" }
        switch status.percentage ?? 100 {
        case 88...: return "battery.100"
        case 63...: return "battery.75"
        case 38...: return "battery.50"
        case 13...: return "battery.25"
        default: return "battery.0"
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 2) {
            footerButton("Settings", symbol: "gearshape") { onOpenSettings(.general) }
            footerButton("Agents", symbol: "cpu") { onOpenSettings(.agents) }
            Spacer()
            Button {
                onOpenLink(AppInfo.authorURL)
            } label: {
                Text(String(localized: "Made by Adrián · v\(AppInfo.version)"))
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .padding(.trailing, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(String(localized: "Open the author’s GitHub profile"))
            .accessibilityLabel(String(localized: "Made by \(AppInfo.authorName). Open GitHub profile"))
            footerButton("Quit", symbol: "power") { onQuit() }
        }
        .padding(.top, 1)
    }

    private func footerButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 10, weight: .medium))
                Text(title.stillonLocalized).font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title.stillonLocalized)
    }
}

// MARK: - Agent row

struct AgentRowView: View, Equatable {
    let agent: AgentSummary
    let protectionState: ProtectionState
    let showActivity: Bool

    static func == (lhs: AgentRowView, rhs: AgentRowView) -> Bool {
        lhs.agent == rhs.agent
            && lhs.protectionState == rhs.protectionState
            && lhs.showActivity == rhs.showActivity
    }

    private var stateTone: StatusTone {
        switch agent.state {
        case .running: .positive
        case .waitingForInput: .attention
        case .idle, .unknown: .neutral
        case .finished: .neutral
        case .notRunning, .notDetected: .neutral
        }
    }

    private var stateText: String {
        guard showActivity else {
            return agent.installed ? String(localized: "Available") : String(localized: "Not detected")
        }
        if agent.state == .notRunning, agent.detail.isEmpty { return String(localized: "Not running") }
        return agent.state.title
    }

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            ZStack {
                if agent.state == .running {
                    // Static halo: no repeating animation, so the popover stays
                    // perfectly smooth and costs nothing while idle.
                    Circle()
                        .stroke(stateTone.color.opacity(0.35), lineWidth: 1.2)
                        .frame(width: 27, height: 27)
                }
                AgentIconTile(symbol: agent.descriptor.symbolName, tint: agent.descriptor.id.tint)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(agent.descriptor.displayName)
                        .font(.stillonRow)
                    if agent.hookInstalled {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(Theme.accent.opacity(0.8))
                            .help("Hook integration installed: task boundaries are exact")
                            .accessibilityLabel("Hook installed")
                    }
                }
                HStack(spacing: 5) {
                    Text(stateText)
                        .font(.system(size: 10.5, weight: agent.state == .running ? .medium : .regular))
                        .foregroundStyle(agent.state == .running
                                         ? AnyShapeStyle(stateTone.color)
                                         : AnyShapeStyle(.secondary))
                    if showActivity, let detail = activityDetail {
                        Text(verbatim: "·").font(.stillonCaption).foregroundStyle(.quaternary)
                        Text(detail)
                            .font(.stillonCaption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            if agent.state == .running, agent.duration >= 1 {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(DurationFormatter.clock(agent.duration))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Running for \(DurationFormatter.short(agent.duration))")
                }
            }

            protectionBadge
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .contentShape(Rectangle())
    }

    private var activityDetail: String? {
        switch agent.evidence {
        case .hook: return String(localized: "verified")
        case .processActivity:
            return agent.confidence == .estimated ? String(localized: "estimated") : nil
        case .installed: return nil
        case .none: return nil
        }
    }

    private var protectionBadge: some View {
        Group {
            if agent.state.requiresProtection {
                switch protectionState {
                case .active:
                    StatusPill(text: String(localized: "Protected"), tone: .positive, showsDot: false, compact: true)
                case .limitedSupport:
                    StatusPill(text: String(localized: "Idle only"), tone: .attention, showsDot: false, compact: true)
                        .help("Closed-lid protection is not set up, so this Mac may sleep when the lid closes.")
                case .attentionRequired, .error:
                    StatusPill(text: String(localized: "Unprotected"), tone: .negative, showsDot: false, compact: true)
                default:
                    EmptyView()
                }
            } else if agent.installed {
                Text(verbatim: "—").font(.stillonCaption).foregroundStyle(.tertiary)
            } else {
                Text("Not installed").font(.system(size: 9.5)).foregroundStyle(.tertiary)
            }
        }
        .frame(minWidth: 56, alignment: .trailing)
    }
}
