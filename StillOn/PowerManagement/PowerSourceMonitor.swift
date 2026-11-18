import Foundation
import IOKit.ps
import Observation

/// Observes battery, external power, Low Power Mode and thermal pressure using
/// public APIs only. Pushes updates instead of polling where macOS supports it.
@MainActor
@Observable
final class PowerSourceMonitor {
    struct Status: Equatable, Sendable {
        var hasBattery = false
        var percentage: Int?
        var isCharging = false
        var isFullyCharged = false
        var isOnAC = true
        var timeRemainingMinutes: Int?
        var isLowPowerMode = false
        var thermalState: ProcessInfo.ThermalState = .nominal

        var isSafeForClosedLid: Bool { isOnAC || !hasBattery }
    }

    private(set) var status = Status()
    private var runLoopSource: CFRunLoopSource?
    private var observers: [NSObjectProtocol] = []
    private var pollTimer: Timer?

    func start() {
        guard runLoopSource == nil else { return }
        refresh()

        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<PowerSourceMonitor>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in monitor.refresh() }
        }, context)?.takeRetainedValue() {
            runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        })
        observers.append(center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        })

        // Battery percentage changes do not always raise an IOPS notification
        // while on AC. A slow refresh is only scheduled while the information
        // is actually needed (protection running or a window visible), so an
        // idle StillOn has no battery timer at all.
    }

    /// Starts or stops the fallback refresh timer. Event notifications remain
    /// active at all times; this only covers percentage drift on AC.
    func setActivePolling(_ active: Bool, interval: TimeInterval = 60) {
        if active {
            guard pollTimer == nil else { return }
            pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        } else {
            pollTimer?.invalidate()
            pollTimer = nil
        }
    }

    func stop() {
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .defaultMode)
        }
        runLoopSource = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func refresh() {
        var updated = status
        updated.thermalState = ProcessInfo.processInfo.thermalState
        updated.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

        if let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() {
            let providingType = IOPSGetProvidingPowerSourceType(snapshot)?.takeRetainedValue() as? String
            updated.isOnAC = providingType != kIOPSBatteryPowerValue

            if let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] {
                for source in sources {
                    guard let description = IOPSGetPowerSourceDescription(snapshot, source)?
                        .takeUnretainedValue() as? [String: Any] else { continue }
                    guard (description[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }

                    updated.hasBattery = (description[kIOPSIsPresentKey] as? Bool) ?? true
                    let current = description[kIOPSCurrentCapacityKey] as? Int
                    let maximum = description[kIOPSMaxCapacityKey] as? Int
                    if let current, let maximum, maximum > 0 {
                        updated.percentage = Int((Double(current) / Double(maximum) * 100).rounded())
                    }
                    updated.isCharging = (description[kIOPSIsChargingKey] as? Bool) ?? false
                    updated.isFullyCharged = (description[kIOPSIsChargedKey] as? Bool) ?? false
                    if !updated.isCharging, let toEmpty = description[kIOPSTimeToEmptyKey] as? Int, toEmpty > 0 {
                        updated.timeRemainingMinutes = toEmpty
                    } else if updated.isCharging, let toFull = description[kIOPSTimeToFullChargeKey] as? Int, toFull > 0 {
                        updated.timeRemainingMinutes = toFull
                    } else {
                        updated.timeRemainingMinutes = nil
                    }
                    break
                }
            }
        }

        if updated.hasBattery, let estimate = IOPSGetTimeRemainingEstimate() as CFTimeInterval?, estimate > 0 {
            if !updated.isCharging { updated.timeRemainingMinutes = Int(estimate / 60) }
        }

        if updated.hasBattery, updated.isCharging {
            updated.isOnAC = true
        }

        status = updated
    }

    // `stop()` is the supported teardown path; the monitor lives for the app's
    // lifetime, so no nonisolated deinit is required.
}
