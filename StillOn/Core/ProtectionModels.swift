import Foundation

/// The protection lifecycle that the popover renders.
///
/// `active` is only ever published after the corresponding mechanism has been
/// verified against the operating system — never optimistically.
enum ProtectionState: String, Codable, Sendable, CaseIterable {
    case inactive
    case activating
    case active
    case limitedSupport
    case unsupported
    case attentionRequired
    case error

    var title: String {
        switch self {
        case .inactive: String(localized: "Inactive")
        case .activating: String(localized: "Activating…")
        case .active: String(localized: "Active")
        case .limitedSupport: String(localized: "Limited Support")
        case .unsupported: String(localized: "Unsupported")
        case .attentionRequired: String(localized: "Attention Required")
        case .error: String(localized: "Error")
        }
    }

    /// Short sentence shown under the main switch.
    var summary: String {
        switch self {
        case .inactive:
            String(localized: "Your Mac follows its normal sleep settings.")
        case .activating:
            String(localized: "Verifying power settings…")
        case .active:
            String(localized: "Protection verified. Your Mac stays awake with the lid closed.")
        case .limitedSupport:
            String(localized: "Idle sleep is prevented, but closing the lid may still sleep this Mac.")
        case .unsupported:
            String(localized: "This Mac cannot keep running with the lid closed.")
        case .attentionRequired:
            String(localized: "Protection needs your attention.")
        case .error:
            String(localized: "Protection could not be enabled.")
        }
    }

    var isProtecting: Bool { self == .active || self == .limitedSupport }
}

/// What StillOn is currently holding on the system.
struct ProtectionLevels: OptionSet, Sendable, Equatable {
    let rawValue: Int

    /// `IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep)`.
    /// Available to any app, never blocks lid-close sleep.
    static let preventIdleSleep = ProtectionLevels(rawValue: 1 << 0)

    /// `pmset disablesleep 1`, applied by the privileged helper.
    /// This is the only public mechanism that survives a closed lid.
    static let preventLidSleep = ProtectionLevels(rawValue: 1 << 1)

    static let none: ProtectionLevels = []
}

/// Result of probing the machine for closed-lid support.
enum ClosedLidCapability: Equatable, Sendable {
    /// A privileged channel is installed, reachable and has proved it can read
    /// and write the documented `SleepDisabled` setting.
    case ready(channel: PrivilegedChannel)
    /// The mechanism exists but must be installed/authorized first.
    case needsInstall
    /// macOS does not expose the required setting on this machine.
    case unavailable(reason: String)
    /// Something is wrong (helper installed but misbehaving).
    case failed(reason: String)

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    /// Whether the user can install/repair the helper from Settings.
    var canInstall: Bool {
        switch self {
        case .needsInstall, .failed: true
        case .ready, .unavailable: false
        }
    }

    var statusLabel: String {
        switch self {
        case .ready(let channel):
            switch channel {
            case .appService: String(localized: "Closed-lid support ready")
            case .legacyHelper: String(localized: "Closed-lid support ready")
            case .administratorPrompt: String(localized: "Closed-lid support needs authorization")
            }
        case .needsInstall: String(localized: "Closed-lid support available after setup")
        case .unavailable: String(localized: "Closed-lid support unavailable")
        case .failed: String(localized: "Closed-lid support unavailable")
        }
    }

    var explanation: String {
        switch self {
        case .ready:
            String(localized: "StillOn can hold the system's SleepDisabled power setting for you and restore it when the task ends.")
        case .needsInstall:
            String(localized: "macOS requires administrator approval for the one power setting that survives a closed lid. StillOn installs a minimal helper limited to that setting.")
        case .unavailable(let reason):
            reason
        case .failed(let reason):
            reason
        }
    }
}

enum PrivilegedChannel: String, Codable, Sendable {
    /// `SMAppService.daemon` + XPC — the modern, signed-build path.
    case appService
    /// A root LaunchDaemon installed from the bundled, signed helper binary.
    case legacyHelper
    /// One-shot SecurityAgent authorization for a single `pmset` transition.
    case administratorPrompt

    var displayName: String {
        switch self {
        case .appService: String(localized: "ServiceManagement helper")
        case .legacyHelper: String(localized: "Privileged helper (XPC)")
        case .administratorPrompt: String(localized: "Administrator authorization")
        }
    }
}

/// Snapshot of everything the UI needs to describe the power protection.
struct ProtectionSnapshot: Equatable, Sendable {
    var state: ProtectionState = .inactive
    var levels: ProtectionLevels = .none
    var detail: String = ProtectionState.inactive.summary
    var startedAt: Date?
    var autoReleaseAt: Date?
    var capability: ClosedLidCapability = .needsInstall
    var idleAssertionHeld = false
    var lidSleepDisabled = false
    var externallyDisabledSleep = false
    var lastError: String?

    static let initial = ProtectionSnapshot()

    var isProtecting: Bool { levels != .none && state.isProtecting }

    var duration: TimeInterval {
        guard let startedAt else { return 0 }
        return Date().timeIntervalSince(startedAt)
    }
}
