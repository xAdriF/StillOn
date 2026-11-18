import SwiftUI

struct PowerSettingsView: View {
    let app: AppState
    @Bindable var settings: SettingsStore

    @State private var showInstallConfirmation = false
    @State private var showRemoveConfirmation = false
    @State private var isInstalling = false
    @State private var installResult: String?
    @State private var showAdvanced = false

    init(app: AppState) {
        self.app = app
        self.settings = app.settings
    }

    private var capability: ClosedLidCapability { app.powerManager.capability }

    var body: some View {
        SettingsPane(title: "Power",
                     subtitle: "How StillOn keeps this Mac awake, and the limits that keep it safe.") {
            compatibilityCard

            SettingsGroup(title: "Battery & power") {
                SettingsToggleRow(
                    title: "Allow protection on battery",
                    subtitle: "Closed-lid protection draws power even while the Mac is idle.",
                    isOn: $settings.allowOnBattery
                )
                Divider().opacity(0.5)
                SettingsToggleRow(
                    title: "Require power adapter",
                    subtitle: "Never start protection unless the Mac is plugged in.",
                    isOn: $settings.requirePowerAdapter
                )
                Divider().opacity(0.5)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Minimum battery level").font(.stillonRow)
                        Spacer()
                        Text("\(settings.batteryFloor)%")
                            .font(.stillonValue)
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: Binding(
                        get: { Double(settings.batteryFloor) },
                        set: { settings.batteryFloor = Int($0) }
                    ), in: 5...60, step: 5)
                    .tint(Theme.accent)
                    Text("Protection stops when the battery reaches this level and the adapter is not connected.")
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SettingsGroup(title: "Limits") {
                HStack {
                    Text("Maximum protection duration").font(.stillonRow)
                    Spacer()
                    Picker("", selection: $settings.maxProtectionMinutes) {
                        Text("No limit").tag(0)
                        Text("1 hour").tag(60)
                        Text("2 hours").tag(120)
                        Text("4 hours").tag(240)
                        Text("8 hours").tag(480)
                        Text("12 hours").tag(720)
                    }
                    .labelsHidden()
                    .frame(width: 130)
                }
                Text("A hard ceiling for a single session. StillOn restores normal sleep settings when it is reached.")
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)


                HStack {
                    Button("Restore power defaults") {
                        settings.restorePowerDefaults()
                        Task { await app.automation.settingsDidChange() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Spacer()
                }
            }

            SettingsGroup(title: "How it works") {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Idle sleep is blocked with an IOKit power assertion. This is unprivileged and always available.", systemImage: "1.circle.fill")
                    Label("Closing the lid is different: macOS asks the hardware to sleep regardless of assertions. Only the documented SleepDisabled power setting prevents it.", systemImage: "2.circle.fill")
                    Label("StillOn changes that one setting through a minimal privileged helper, verifies it by reading the system back, and restores the previous value when the task ends.", systemImage: "3.circle.fill")
                }
                .font(.stillonCaption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                DisclosureGroup("Manual command", isExpanded: $showAdvanced) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("You can apply the same setting yourself. StillOn will detect it and will not claim the setting as its own.")
                            .font(.stillonCaption)
                            .foregroundStyle(.secondary)
                        Text("sudo pmset -a disablesleep 1\nsudo pmset -a disablesleep 0")
                            .font(.system(size: 10, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.subtleFill))
                    }
                    .padding(.top, 6)
                }
                .font(.stillonCaption)
            }
        }
        .alert("Install closed-lid helper?", isPresented: $showInstallConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Install") {
                Task {
                    isInstalling = true
                    installResult = await app.installClosedLidSupport()
                    isInstalling = false
                }
            }
        } message: {
            Text("macOS will ask for your administrator password. StillOn installs a small signed background helper that can change exactly one power setting (SleepDisabled). It is removed when you uninstall StillOn.")
        }
        .alert("Remove the helper?", isPresented: $showRemoveConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                Task {
                    isInstalling = true
                    _ = await app.uninstallHelper()
                    isInstalling = false
                    installResult = "Helper removed. Normal sleep behavior restored."
                }
            }
        } message: {
            Text("StillOn will restore normal sleep settings and delete its background helper. Closed-lid protection will stop working until you install it again.")
        }
    }

    private var compatibilityCard: some View {
        CardSurface(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    Image(systemName: capabilityIcon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(capabilityTone.color)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(capability.statusLabel)
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(capability.explanation)
                            .font(.stillonCaption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    StatusPill(text: capability.isReady ? "Ready" : "Setup",
                               tone: capability.isReady ? .positive : .attention)
                }

                HStack(spacing: 8) {
                    if capability.canInstall {
                        Button {
                            showInstallConfirmation = true
                        } label: {
                            if isInstalling {
                                HStack(spacing: 5) {
                                    ProgressView().controlSize(.small)
                                    Text("Working…")
                                }
                            } else {
                                Text("Install closed-lid support")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(Theme.accent)
                        .disabled(isInstalling)
                    }
                    if app.powerManager.helper.helperInstalledOnDisk {
                        Button("Remove helper") { showRemoveConfirmation = true }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(isInstalling)
                    }
                    Spacer()
                }

                if let installResult {
                    Text(installResult)
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().opacity(0.5)

                HStack(spacing: 14) {
                    stat("Channel", app.powerManager.helper.channel?.displayName ?? "—")
                    stat("SleepDisabled", app.powerManager.snapshot.lidSleepDisabled ? "1" : "0")
                    stat("Lid", app.safety.isLidClosed ? String(localized: "Closed") : String(localized: "Open"))
                }

                if app.powerManager.snapshot.externallyDisabledSleep {
                    Label("Another tool has already disabled sleep on this Mac. StillOn will not change it unless you start protection.",
                          systemImage: "info.circle")
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title.stillonLocalized).font(.system(size: 9)).foregroundStyle(.tertiary)
            Text(value).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
        }
    }

    private var capabilityTone: StatusTone {
        switch capability {
        case .ready: .positive
        case .needsInstall: .attention
        case .unavailable, .failed: .negative
        }
    }

    private var capabilityIcon: String {
        switch capability {
        case .ready: "checkmark.shield.fill"
        case .needsInstall: "lock.shield"
        case .unavailable: "xmark.shield"
        case .failed: "exclamationmark.shield"
        }
    }
}
