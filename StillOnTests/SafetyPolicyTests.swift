import XCTest
@testable import StillOn

final class SafetyPolicyTests: XCTestCase {
    private func input(battery: Int? = 80,
                       charging: Bool = false,
                       onAC: Bool = false,
                       hasBattery: Bool = true,
                       allowOnBattery: Bool = true,
                       requireAdapter: Bool = false,
                       floor: Int = 20,
                       thermal: ProcessInfo.ThermalState = .nominal,
                       lowPower: Bool = false,
                       lidClosed: Bool = false,
                       engaged: Bool = false) -> SafetyInput {
        SafetyInput(hasBattery: hasBattery,
                    batteryPercent: battery,
                    isCharging: charging,
                    isOnAC: onAC,
                    allowOnBattery: allowOnBattery,
                    requirePowerAdapter: requireAdapter,
                    batteryFloor: floor,
                    thermalState: thermal,
                    isLowPowerMode: lowPower,
                    lidClosed: lidClosed,
                    isEngaged: engaged)
    }

    func testHealthyBatteryAllowsProtection() {
        let decision = SafetyPolicy.evaluate(input(battery: 80))
        XCTAssertTrue(decision.isAllowed)
        XCTAssertTrue(decision.warnings.isEmpty)
    }

    func testBatteryFloorBlocks() {
        let decision = SafetyPolicy.evaluate(input(battery: 15, floor: 20))
        guard case .stop(let reason) = decision else {
            return XCTFail("Expected a stop decision, got \(decision)")
        }
        XCTAssertTrue(reason.contains("15%"))
        XCTAssertTrue(reason.contains("20%"))
    }

    func testBatteryAtFloorIsBlockedButChargingIsFine() {
        XCTAssertFalse(SafetyPolicy.evaluate(input(battery: 20, floor: 20)).isAllowed)
        XCTAssertTrue(SafetyPolicy.evaluate(input(battery: 20, charging: true, floor: 20)).isAllowed)
    }

    func testBatteryFloorDoesNotMatterOnAC() {
        let decision = SafetyPolicy.evaluate(input(battery: 5, onAC: true, floor: 20))
        XCTAssertTrue(decision.isAllowed)
    }

    func testAdapterRequirement() {
        XCTAssertFalse(SafetyPolicy.evaluate(input(battery: 90, requireAdapter: true)).isAllowed)
        XCTAssertTrue(SafetyPolicy.evaluate(input(battery: 90, onAC: true, requireAdapter: true)).isAllowed)
    }

    func testBatteryNotAllowedSetting() {
        XCTAssertFalse(SafetyPolicy.evaluate(input(battery: 90, allowOnBattery: false)).isAllowed)
        XCTAssertTrue(SafetyPolicy.evaluate(input(battery: 90, onAC: true, allowOnBattery: false)).isAllowed)
    }

    func testCriticalThermalBlocks() {
        let decision = SafetyPolicy.evaluate(input(battery: 90, onAC: true, thermal: .critical, engaged: true))
        guard case .stop(let reason) = decision else {
            return XCTFail("Expected a stop decision, got \(decision)")
        }
        XCTAssertFalse(reason.isEmpty, "a stop decision must explain itself")
        XCTAssertTrue(reason.contains("crítica") || reason.lowercased().contains("thermal"),
                      "reason should mention thermal pressure in the active language")
    }

    func testSeriousThermalOnlyWarns() {
        let decision = SafetyPolicy.evaluate(input(battery: 90, onAC: true, thermal: .serious))
        XCTAssertTrue(decision.isAllowed)
        XCTAssertEqual(decision.warnings.count, 1)
    }

    func testLidClosedWarningIsAlwaysShown() {
        let warnings = SafetyPolicy.evaluate(input(battery: 90, onAC: true,
                                                   lidClosed: true, engaged: true)).warnings
        XCTAssertFalse(warnings.isEmpty)
        XCTAssertTrue(warnings.contains { $0.contains("mochila") || $0.contains("bag") })
    }

    func testDesktopWithoutBattery() {
        let decision = SafetyPolicy.evaluate(input(battery: nil, hasBattery: false, floor: 20))
        XCTAssertTrue(decision.isAllowed)
    }

    func testLowPowerModeWarns() {
        let decision = SafetyPolicy.evaluate(input(battery: 90, onAC: true, lowPower: true))
        XCTAssertTrue(decision.isAllowed)
        XCTAssertTrue(decision.warnings.contains {
            $0.contains("bajo consumo") || $0.contains("Low Power Mode")
        })
    }

    // MARK: - Blocked banner guidance

    private func guidance(onAC: Bool = false, percent: Int? = 50, requireAdapter: Bool = false,
                          allowBattery: Bool = true, hot: Bool = false) -> AppState.BlockedGuidance? {
        AppState.blockedGuidance(isOnAC: onAC, isCharging: false, batteryPercent: percent,
                                 requirePowerAdapter: requireAdapter, allowOnBattery: allowBattery,
                                 batteryFloor: 20, thermalCritical: hot)
    }

    func testBelowFloorWithBatteryOffAsksForTheCharger() {
        // Turning on battery protection would not help at 10 %: say "charger".
        XCTAssertEqual(guidance(percent: 10, allowBattery: false), .batteryBelowFloorConnectCharger)
    }

    func testBlockedGuidanceCases() {
        XCTAssertEqual(guidance(percent: 50, allowBattery: false), .allowBattery)
        XCTAssertEqual(guidance(percent: 10, allowBattery: true), .batteryBelowFloor)
        XCTAssertEqual(guidance(requireAdapter: true), .connectAdapter)
        XCTAssertEqual(guidance(onAC: true, hot: true), .tooHot)
        XCTAssertNil(guidance(onAC: true, percent: 5, allowBattery: false))
    }
}
