import SwiftUI

struct OnboardingView: View {
    let app: AppState
    let onFinished: () -> Void

    @State private var step = 0
    @State private var setupClosedLid = true
    @State private var installMessage: String?
    @State private var isWorking = false

    private var settings: SettingsStore { app.settings }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0: meetStep
                case 1: agentsStep
                default: enableStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: step == 0 ? .center : .top)
            .padding(.horizontal, 34)
            .padding(.top, step == 0 ? 0 : 30)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .id(step)

            footer
        }
        .frame(width: 560, height: 600)
        .background(
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                RadialGradient(colors: [Theme.accent.opacity(0.10), .clear],
                               center: .top, startRadius: 10, endRadius: 420)
            }
        )
        .animation(.snappy(duration: 0.3), value: step)
    }

    // MARK: Step 1

    private var meetStep: some View {
        VStack(spacing: 20) {
            Image("AppMark")
                .resizable()
                .interpolation(.high)
                .frame(width: 104, height: 104)
                .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                .padding(.top, 26)

            VStack(spacing: 8) {
                Text("Meet StillOn.")
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                Text("Close your Mac. Keep your AI working.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 12) {
                bullet("sparkles", "Your agents keep running",
                       "StillOn keeps the Mac awake while Claude Code, Codex CLI or another agent is working.")
                bullet("laptopcomputer.and.arrow.down", "The lid is the hard part",
                       "macOS sleeps a laptop when the lid closes, even if an app asked it not to. StillOn uses the one documented setting that prevents it — verified, never assumed.")
                bullet("shield.lefthalf.filled", "Safe by design",
                       "Battery floors, thermal checks and an automatic restore keep your Mac out of trouble.")
            }
            .padding(.top, 6)
            .frame(maxWidth: 440)
        }
    }

    // MARK: Step 2

    private var agentsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Connect your agents.")
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                Text("StillOn looked for supported tools on this Mac. You can change this later.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }

            let detected = app.monitor.summaries.filter(\.installed)
            if detected.isEmpty {
                Text("No supported agents were detected. You can add custom agents later in Settings ▸ Agents.")
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
            VStack(spacing: 0) {
                ForEach(Array(detected.enumerated()), id: \.element.id) { index, agent in
                    HStack(spacing: 10) {
                        AgentIconTile(symbol: agent.descriptor.symbolName, tint: agent.descriptor.id.tint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(agent.descriptor.displayName).font(.stillonRow)
                            Text(agent.installed ? String(localized: "Found on this Mac") : String(localized: "Not detected"))
                                .font(.stillonCaption)
                                .foregroundStyle(agent.installed ? .secondary : .tertiary)
                        }
                        Spacer()
                        if agent.hookInstalled {
                            StatusPill(text: "Hook active", tone: .positive, compact: true)
                        } else if agent.descriptor.supportsHooks, agent.installed {
                            Button("Connect") {
                                installMessage = app.installHooks(for: agent.descriptor.id)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        } else if agent.installed {
                            StatusPill(text: "Activity only", tone: .neutral, compact: true)
                        } else {
                            Text("—").foregroundStyle(.quaternary)
                        }
                    }
                    .padding(.vertical, 9)
                    if index < detected.count - 1 { Divider().opacity(0.45) }
                }
            }
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(Theme.cardFill)
                    .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .strokeBorder(Theme.cardStroke, lineWidth: 0.5))
            )
            }

            if let installMessage {
                Text(installMessage)
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Hooks are optional. Without them StillOn estimates activity from CPU time and labels it as estimated.")
                .font(.stillonCaption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Step 3

    private var enableStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Stay on. Stay productive.")
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                Text("You decide when. A timer handles the rest.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 12) {
                bullet("bolt.fill", "Idle sleep",
                       "Blocked with a standard IOKit assertion. No permissions required.")
                bullet("lock.shield", "Closed lid",
                       "Needs a one-time administrator approval for a helper that changes exactly one power setting.")
                bullet("thermometer.medium", "Safety",
                       "StillOn stops below your battery floor, on critical thermal pressure, and never claims more than the Mac can do.")
            }

            Divider().opacity(0.5)

            VStack(alignment: .leading, spacing: 12) {
                Text("Turn on “Keep Mac Awake” whenever you need it, or pick a timer (15 minutes to 24 hours). Agents are listed for context, but only you start protection.")
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !app.powerManager.capability.isReady {
                    Toggle(isOn: $setupClosedLid) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Set up closed-lid support").font(.stillonRow)
                            Text("Asks for your administrator password once.")
                                .font(.stillonCaption).foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.stillon)
                }
            }

            Text("Never keep a working MacBook inside a bag or a closed compartment, even with StillOn active.")
                .font(.stillonCaption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 10) {
            if step > 0 {
                Button("Back") { step -= 1 }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
            Spacer()
            stepIndicator
            Spacer()
            if step < 2 {
                Button("Continue") { step += 1 }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(Theme.accent)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button(isWorking ? "Setting up…" : "Enable StillOn") {
                    Task { await finish() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Theme.accent)
                .disabled(isWorking)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
    }

    private var stepIndicator: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(index == step ? Theme.accent : Color.secondary.opacity(0.25))
                    .frame(width: index == step ? 16 : 6, height: 6)
                    .animation(.snappy(duration: 0.2), value: step)
            }
        }
        .accessibilityLabel("Step \(step + 1) of 3")
    }

    private func bullet(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 18, height: 18)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title.stillonLocalized).font(.system(size: 12, weight: .semibold))
                Text(text.stillonLocalized)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func finish() async {
        isWorking = true
        settings.hasCompletedOnboarding = true
        settings.lastSeenVersion = AppInfo.version
        if !app.powerManager.capability.isReady {
            if setupClosedLid {
                installMessage = await app.installClosedLidSupport()
            } else {
                app.diagnostics.info("Onboarding", "Closed-lid setup skipped")
            }
        }
        app.requestNotificationPermissionIfNeeded()
        isWorking = false
        onFinished()
    }
}
