import SwiftUI

struct AgentsSettingsView: View {
    let app: AppState
    @Bindable var settings: SettingsStore

    @State private var statusMessage: [String: String] = [:]
    @State private var newAgentName = ""
    @State private var newAgentExecutable = ""
    @State private var showAddAgent = false

    init(app: AppState) {
        self.app = app
        self.settings = app.settings
    }

    var body: some View {
        SettingsPane(title: "Agents",
                     subtitle: "StillOn only observes process names, CPU counters and — when you install them — hook events. It never reads prompts, code or transcripts.") {
            SettingsGroup(title: "When agents finish") {
                SettingsToggleRow(
                    title: "Turn off when my agents finish",
                    subtitle: "Once every agent that was working stops, StillOn waits a few minutes and restores normal sleep. Agents never turn protection on.",
                    isOn: Binding(
                        get: { settings.stopWhenAgentsFinish },
                        set: { newValue in
                            settings.stopWhenAgentsFinish = newValue
                            Task { await app.automation.settingsDidChange() }
                        }
                    )
                )
                Divider().opacity(0.5)
                HStack {
                    Text("Wait before turning off".stillonLocalized).font(.stillonRow)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { settings.agentFinishGraceMinutes },
                        set: { settings.agentFinishGraceMinutes = $0 }
                    )) {
                        ForEach([1, 2, 5, 10, 15, 30], id: \.self) { minutes in
                            Text(String(localized: "\(minutes) min")).tag(minutes)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 100)
                    .disabled(!settings.stopWhenAgentsFinish)
                }
                Text("Works best with hooks installed: they report exactly when a task ends. Without them, StillOn estimates from CPU activity.".stillonLocalized)
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SettingsGroup(title: "Integrations") {
                ForEach(Array(ProviderRegistry.builtins.enumerated()), id: \.element.id) { index, descriptor in
                    let summary = app.monitor.summaries.first { $0.descriptor.id == descriptor.id }
                    agentRow(descriptor: descriptor, summary: summary)
                    if index < ProviderRegistry.builtins.count - 1 {
                        Divider().opacity(0.45)
                    }
                }
            }

            SettingsGroup(title: "Custom agents") {
                if settings.customAgents.isEmpty {
                    Text("Add any CLI agent by executable name. StillOn matches the process and estimates activity from CPU time.")
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(settings.customAgents) { agent in
                        HStack(spacing: 9) {
                            AgentIconTile(symbol: "cpu", tint: AgentProviderID.custom(agent.name).tint)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(agent.name).font(.stillonRow)
                                Text(agent.executableName)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { settings.isProviderEnabled(.custom(agent.name)) },
                                set: { settings.setProvider(.custom(agent.name), enabled: $0) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.stillon)
                            .controlSize(.small)
                            .tint(Theme.accent)
                            Button {
                                removeCustomAgent(agent)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Remove \(agent.name)")
                        }
                    }
                }

                if showAddAgent {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Display name", text: $newAgentName)
                            .textFieldStyle(.roundedBorder)
                        TextField("Executable name (e.g. aider)", text: $newAgentExecutable)
                            .textFieldStyle(.roundedBorder)
                        HStack {
                            Button("Add") { addCustomAgent() }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .tint(Theme.accent)
                                .disabled(!canAdd)
                            Button("Cancel") {
                                showAddAgent = false
                                newAgentName = ""
                                newAgentExecutable = ""
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Spacer()
                        }
                    }
                    .padding(.top, 2)
                } else {
                    Button {
                        showAddAgent = true
                    } label: {
                        Label("Add custom agent", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            SettingsGroup(title: "Detection quality") {
                Text("Claude Code and Codex CLI can report exact task boundaries through documented hooks. Other agents are observed through process activity, which is reported as estimated and never as a verified task state.")
                    .font(.stillonCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var canAdd: Bool {
        !newAgentName.trimmingCharacters(in: .whitespaces).isEmpty
            && !newAgentExecutable.trimmingCharacters(in: .whitespaces).isEmpty
    }

    @ViewBuilder
    private func agentRow(descriptor: AgentProviderDescriptor,
                          summary: AgentSummary?) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 9) {
                AgentIconTile(symbol: descriptor.symbolName, tint: descriptor.id.tint)

                VStack(alignment: .leading, spacing: 1) {
                    Text(descriptor.displayName).font(.stillonRow)
                    HStack(spacing: 5) {
                        Text(summary?.installed == true ? String(localized: "Installed") : String(localized: "Not detected"))
                            .font(.stillonCaption)
                            .foregroundStyle(summary?.installed == true ? .secondary : .tertiary)
                        if descriptor.supportsHooks {
                            Text("·").font(.stillonCaption).foregroundStyle(.quaternary)
                            Text(summary?.hookInstalled == true ? String(localized: "Hook active") : String(localized: "No hook"))
                                .font(.stillonCaption)
                                .foregroundStyle(summary?.hookInstalled == true
                                                 ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary))
                        }
                    }
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { settings.isProviderEnabled(descriptor.id) },
                    set: { settings.setProvider(descriptor.id, enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(.stillon)
                .accessibilityLabel("Enable \(descriptor.displayName)")
            }

            Text(descriptor.detectionQuality)
                .font(.stillonCaption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if descriptor.supportsHooks {
                HStack(spacing: 8) {
                    if summary?.hookInstalled == true {
                        Button("Remove hook") {
                            app.uninstallHooks(for: descriptor.id)
                            statusMessage[descriptor.key] = "Hook removed."
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else {
                        Button("Install hook") {
                            statusMessage[descriptor.key] = app.installHooks(for: descriptor.id)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    if let message = statusMessage[descriptor.key] {
                        Text(message)
                            .font(.stillonCaption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func addCustomAgent() {
        let name = newAgentName.trimmingCharacters(in: .whitespaces)
        let executable = newAgentExecutable.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !executable.isEmpty else { return }
        var agents = settings.customAgents
        guard !agents.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return }
        agents.append(CustomAgentDefinition(name: name, executableName: executable))
        settings.customAgents = agents
        settings.setProvider(.custom(name), enabled: true)
        newAgentName = ""
        newAgentExecutable = ""
        showAddAgent = false
    }

    private func removeCustomAgent(_ agent: CustomAgentDefinition) {
        var agents = settings.customAgents
        agents.removeAll { $0.id == agent.id }
        settings.customAgents = agents
        settings.setProvider(.custom(agent.name), enabled: false)
    }
}
