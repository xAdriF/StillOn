import XCTest
@testable import StillOn

final class PowerSettingsParsingTests: XCTestCase {
    private let pmsetWithSleepDisabled = """
    System-wide power settings:
    Currently in use:
     standby              1
     SleepDisabled        1
     Sleep On Power Button 1
     displaysleep         10
    """

    private let pmsetWithoutSleepDisabled = """
    System-wide power settings:
    Currently in use:
     standby              1
     Sleep On Power Button 1
     displaysleep         10
    """

    func testParsesEnabledSleepDisabled() {
        XCTAssertTrue(PMSettingsProbe.sleepDisabled(fromPMSetOutput: pmsetWithSleepDisabled))
    }

    func testAbsentKeyMeansDisabled() {
        XCTAssertFalse(PMSettingsProbe.sleepDisabled(fromPMSetOutput: pmsetWithoutSleepDisabled))
    }

    func testExplicitZeroIsFalse() {
        XCTAssertFalse(PMSettingsProbe.sleepDisabled(fromPMSetOutput: "Currently in use:\n SleepDisabled 0"))
    }

    func testNoiseIsIgnored() {
        XCTAssertFalse(PMSettingsProbe.sleepDisabled(fromPMSetOutput: "garbage\nmore garbage"))
    }

    func testValidOutputDetection() {
        XCTAssertTrue(PMSettingsProbe.looksLikeValidOutput(pmsetWithSleepDisabled))
        XCTAssertTrue(PMSettingsProbe.looksLikeValidOutput("SleepDisabled 1"))
        XCTAssertFalse(PMSettingsProbe.looksLikeValidOutput("permission denied"))
    }

    func testACPowerParsing() {
        XCTAssertEqual(PMSettingsProbe.isOnACPower(fromBatteryOutput: "Now drawing from 'AC Power'"), true)
        XCTAssertEqual(PMSettingsProbe.isOnACPower(fromBatteryOutput: "Now drawing from 'Battery Power'"), false)
        XCTAssertNil(PMSettingsProbe.isOnACPower(fromBatteryOutput: ""))
    }

    func testCapabilitySemantics() {
        XCTAssertTrue(ClosedLidCapability.ready(channel: .legacyHelper).isReady)
        XCTAssertTrue(ClosedLidCapability.needsInstall.canInstall)
        XCTAssertTrue(ClosedLidCapability.failed(reason: "x").canInstall)
        XCTAssertFalse(ClosedLidCapability.unavailable(reason: "x").canInstall)
        XCTAssertFalse(ClosedLidCapability.unavailable(reason: "x").isReady)
    }

    func testProtectionStateTextIsNeverOptimistic() {
        XCTAssertTrue(ProtectionState.active.isProtecting)
        XCTAssertFalse(ProtectionState.activating.isProtecting)
        XCTAssertFalse(ProtectionState.inactive.isProtecting)
        XCTAssertTrue(ProtectionState.limitedSupport.summary.contains("tapa") ||
                      ProtectionState.limitedSupport.summary.lowercased().contains("lid"))
    }

    func testPowerLedgerRoundTrip() throws {
        let ledger = PowerLedger(engaged: true,
                                 previousSleepDisabled: false,
                                 appliedSleepDisabled: true,
                                 startedAt: Date(timeIntervalSince1970: 1_700_000_000),
                                 channel: "legacyHelper",
                                 appVersion: "1.0.0")
        let data = try JSONEncoder().encode(ledger)
        let decoded = try JSONDecoder().decode(PowerLedger.self, from: data)
        XCTAssertEqual(decoded, ledger)
    }

    func testFirstEngagementRecordsCurrentValue() {
        XCTAssertFalse(PowerManager.originalSleepDisabled(current: false, alreadyEngaged: false, recorded: false))
        // Another tool had already disabled sleep: restore that, not 0.
        XCTAssertTrue(PowerManager.originalSleepDisabled(current: true, alreadyEngaged: false, recorded: false))
    }

    func testReEngagementKeepsTheOriginalValue() {
        // After wake or a relaunch StillOn's own `1` is current; the user's `0`
        // must survive so turning protection off restores normal sleep.
        XCTAssertFalse(PowerManager.originalSleepDisabled(current: true, alreadyEngaged: true, recorded: false))
    }
}
