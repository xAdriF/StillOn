import AppIntents

// Shortcuts actions. They run inside the app (launched in the background if
// needed) and go through the same `StillOnControl` as the terminal commands.

struct KeepAwakeIntent: AppIntent {
    static var title: LocalizedStringResource = "Keep Mac Awake"
    static var description = IntentDescription(
        "Turns StillOn on, until you turn it off or for the minutes you choose.")
    static var openAppWhenRun = false

    @Parameter(title: "Minutes",
               description: "Leave empty to stay on until you turn it off.",
               inclusiveRange: (1, 1_440))
    var minutes: Int?

    static var parameterSummary: some ParameterSummary {
        Summary("Keep Mac awake for \(\.$minutes) minutes")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let reply = await StillOnControl.shared.handle(.on(minutes: minutes))
        guard reply.ok else { throw StillOnIntentError.failed(reply.message) }
        return .result(value: reply.isProtecting, dialog: IntentDialog(stringLiteral: reply.message))
    }
}

struct AllowSleepIntent: AppIntent {
    static var title: LocalizedStringResource = "Allow Mac to Sleep"
    static var description = IntentDescription("Turns StillOn off and restores normal sleep.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let reply = await StillOnControl.shared.handle(.off)
        guard reply.ok else { throw StillOnIntentError.failed(reply.message) }
        return .result(value: reply.isProtecting, dialog: IntentDialog(stringLiteral: reply.message))
    }
}

struct GetStillOnStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Is StillOn On?"
    static var description = IntentDescription("Returns whether StillOn is keeping this Mac awake.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let reply = await StillOnControl.shared.handle(.status)
        return .result(value: reply.isProtecting, dialog: IntentDialog(stringLiteral: reply.message))
    }
}

enum StillOnIntentError: Error, CustomLocalizedStringResourceConvertible {
    case failed(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .failed(let message): LocalizedStringResource(stringLiteral: message)
        }
    }
}

struct StillOnShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: KeepAwakeIntent(),
                    phrases: ["Keep my Mac awake with \(.applicationName)",
                              "Turn on \(.applicationName)"],
                    shortTitle: "Keep Mac Awake",
                    systemImageName: "cup.and.saucer.fill")
        AppShortcut(intent: AllowSleepIntent(),
                    phrases: ["Let my Mac sleep with \(.applicationName)",
                              "Turn off \(.applicationName)"],
                    shortTitle: "Allow Sleep",
                    systemImageName: "moon.zzz")
        AppShortcut(intent: GetStillOnStatusIntent(),
                    phrases: ["Is \(.applicationName) on"],
                    shortTitle: "StillOn Status",
                    systemImageName: "questionmark.circle")
    }
}
