import Foundation
import IOKit.pwr_mgt

/// Wrapper around the public IOKit power assertion API.
///
/// This is the *unprivileged* half of StillOn: it keeps the machine from idling
/// to sleep while the lid is open. It deliberately does not pretend to stop
/// clamshell sleep — that requires the privileged `SleepDisabled` setting.
final class IdleSleepAssertion {
    private var assertionID: IOPMAssertionID = 0
    private(set) var isHeld = false

    /// Creates the assertion and verifies the kernel returned a valid handle.
    @discardableResult
    func acquire(reason: String = "StillOn is protecting an AI task") -> Bool {
        guard !isHeld else { return true }
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &id
        )
        guard result == kIOReturnSuccess, id != 0 else {
            Log.power.error("IOPMAssertionCreateWithName failed with \(result, privacy: .public)")
            return false
        }
        assertionID = id
        isHeld = true
        return true
    }

    func release() {
        guard isHeld else { return }
        _ = IOPMAssertionRelease(assertionID)
        assertionID = 0
        isHeld = false
    }

    deinit {
        if isHeld { _ = IOPMAssertionRelease(assertionID) }
    }
}

/// Reads the physical lid state from the IORegistry. This is public, documented
/// IOKit data and needs no privileges.
enum LidStateReader {
    struct State: Equatable, Sendable {
        var isClosed: Bool
        var causesSleep: Bool

        static let open = State(isClosed: false, causesSleep: true)
    }

    static func current() -> State {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IOService:/IOResources/IOPMrootDomain")
        guard entry != 0 else { return .open }
        defer { IOObjectRelease(entry) }

        func boolProperty(_ key: String) -> Bool? {
            guard let value = IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? Bool else { return nil }
            return value
        }

        let closed = boolProperty("AppleClamshellState") ?? false
        // Default is `true`: if macOS does not expose the flag we assume closing
        // the lid sleeps the machine rather than promising otherwise.
        let causesSleep = boolProperty("AppleClamshellCausesSleep") ?? true
        return State(isClosed: closed, causesSleep: causesSleep)
    }
}
