import Foundation
import Observation

/// Pure decision model for "is it safe to keep this Mac awake right now?".
///
/// Keeping a closed MacBook awake draws power and produces heat, so StillOn
/// refuses configurations that could strand a hot machine in a bag.
struct SafetyInput: Equatable, Sendable {
    var hasBattery: Bool
    var batteryPercent: Int?
    var isCharging: Bool
    var isOnAC: Bool
    var allowOnBattery: Bool
    var requirePowerAdapter: Bool
    var batteryFloor: Int
    var thermalState: ProcessInfo.ThermalState
    var isLowPowerMode: Bool
    var lidClosed: Bool
    var isEngaged: Bool
}

enum SafetyDecision: Equatable, Sendable {
    case allow(warnings: [String])
    case stop(reason: String)
    case block(reason: String)

    var isAllowed: Bool {
        if case .allow = self { return true }
        return false
    }

    var blockReason: String? {
        switch self {
        case .block(let reason), .stop(let reason): reason
        case .allow: nil
        }
    }

    var warnings: [String] {
        if case .allow(let warnings) = self { return warnings }
        return []
    }
}

enum SafetyPolicy {
    static func evaluate(_ input: SafetyInput) -> SafetyDecision {
        var warnings: [String] = []

        if input.hasBattery {
            if input.requirePowerAdapter, !input.isOnAC {
                return .block(reason: String(localized: "Connect a power adapter."))
            }
            if !input.allowOnBattery, !input.isOnAC {
                return .block(reason: String(localized: "Battery protection is off in Settings."))
            }
            if let percent = input.batteryPercent {
                // The floor only matters when the Mac is actually running on
                // battery; on AC the machine is powered regardless of charge.
                if percent <= input.batteryFloor, !input.isOnAC, !input.isCharging {
                    // Explicit keys + format: the two-interpolation key must match
                    // the catalog exactly.
                    let key = input.isEngaged
                        ? "Battery %1$lld%% (floor %2$lld%%). Protection stopped."
                        : "Battery %1$lld%% (floor %2$lld%%). Protection blocked."
                    let reason = String(format: NSLocalizedString(key, comment: ""),
                                        percent, input.batteryFloor)
                    return .stop(reason: reason)
                }
                if !input.isOnAC, percent <= input.batteryFloor + 10 {
                    warnings.append(String(format: NSLocalizedString("Battery is low (%lld%%).", comment: ""),
                                           percent))
                }
            }
            if input.isEngaged, !input.isOnAC {
                warnings.append(input.lidClosed
                                ? String(localized: "On battery with the lid closed: drains fast.")
                                : String(localized: "On battery. Protection drains faster."))
            }
        }

        switch input.thermalState {
        case .critical:
            let reason = input.isEngaged
                ? String(localized: "Critical thermal pressure. Protection stopped.")
                : String(localized: "Critical thermal pressure. Protection blocked.")
            return .stop(reason: reason)
        case .serious:
            warnings.append(String(localized: "The Mac is warm. Keep it ventilated."))
        default:
            break
        }

        if input.isLowPowerMode {
            warnings.append(String(localized: "Low Power Mode may throttle your agents."))
        }

        if input.lidClosed, input.isEngaged {
            warnings.append(String(localized: "Never keep it in a bag or unventilated space."))
        }

        return .allow(warnings: warnings)
    }
}

/// Evaluates safety continuously and can force a release when conditions change
/// (battery floor reached, thermal pressure, adapter unplugged).
@MainActor
@Observable
final class SafetyManager {
    private(set) var decision: SafetyDecision = .allow(warnings: [])
    private(set) var warnings: [String] = []
    private(set) var blockedReason: String?

    private let power: PowerSourceMonitor
    private var cachedLidState: LidStateReader.State?
    private var lidReadAt = Date.distantPast

    init(power: PowerSourceMonitor) {
        self.power = power
    }

    /// The IORegistry read is cheap but not free; several views and the
    /// automation loop ask for the lid within the same second.
    private func lidState() -> LidStateReader.State {
        if Date().timeIntervalSince(lidReadAt) < 1.5, let cached = cachedLidState {
            return cached
        }
        let value = LidStateReader.current()
        cachedLidState = value
        lidReadAt = Date()
        return value
    }

    func evaluate(settings: SettingsStore, isEngaged: Bool) -> SafetyDecision {
        let lidState = lidState()
        let input = SafetyInput(
            hasBattery: power.status.hasBattery,
            batteryPercent: power.status.percentage,
            isCharging: power.status.isCharging,
            isOnAC: power.status.isOnAC,
            allowOnBattery: settings.allowOnBattery,
            requirePowerAdapter: settings.requirePowerAdapter,
            batteryFloor: settings.batteryFloor,
            thermalState: power.status.thermalState,
            isLowPowerMode: power.status.isLowPowerMode,
            lidClosed: lidState.isClosed,
            isEngaged: isEngaged
        )
        let result = SafetyPolicy.evaluate(input)
        decision = result
        warnings = result.warnings
        blockedReason = result.blockReason
        return result
    }

    var isLidClosed: Bool { lidState().isClosed }
    var lidCausesSleep: Bool { lidState().causesSleep }
}
