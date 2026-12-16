import Observation
import XCTest
@testable import StillOn

@MainActor
final class SettingsStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        suiteName = "stillon.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    /// Settings switches stayed visually unchanged because nothing told
    /// SwiftUI that a stored value had been written.
    func testWritingASettingNotifiesObservers() {
        let store = SettingsStore(defaults: defaults)
        let changed = expectation(description: "observer notified")
        withObservationTracking {
            _ = store.stopWhenAgentsFinish
        } onChange: {
            changed.fulfill()
        }
        store.stopWhenAgentsFinish.toggle()
        wait(for: [changed], timeout: 1)
    }

    func testDefaultsAreSafe() {
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.batteryFloor, 20)
        XCTAssertTrue(store.allowOnBattery)
        XCTAssertFalse(store.requirePowerAdapter)
        XCTAssertEqual(store.maxProtectionMinutes, 240)
        XCTAssertFalse(store.hasCompletedOnboarding)
        XCTAssertFalse(store.closedLidConsentGiven)
        XCTAssertEqual(store.appearance, .system)
    }

    func testProviderToggles() {
        let store = SettingsStore(defaults: defaults)
        let all = ProviderRegistry.builtins.map(\.key)
        XCTAssertEqual(Set(store.enabledProviderKeys), Set(all))

        store.setProvider(.codex, enabled: false)
        XCTAssertFalse(store.isProviderEnabled(.codex))
        XCTAssertTrue(store.isProviderEnabled(.claudeCode))

        store.setProvider(.codex, enabled: true)
        XCTAssertTrue(store.isProviderEnabled(.codex))
        XCTAssertEqual(store.enabledProviderKeys.filter { $0 == "codex" }.count, 1)
    }

    func testCustomAgentsPersist() {
        let store = SettingsStore(defaults: defaults)
        store.customAgents = [CustomAgentDefinition(name: "Aider", executableName: "aider")]
        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.customAgents.count, 1)
        XCTAssertEqual(reloaded.customAgents.first?.executableName, "aider")
    }

    func testRestorePowerDefaults() {
        let store = SettingsStore(defaults: defaults)
        store.batteryFloor = 50
        store.maxProtectionMinutes = 0
        store.allowOnBattery = false
        store.restorePowerDefaults()
        XCTAssertEqual(store.batteryFloor, 20)
        XCTAssertEqual(store.maxProtectionMinutes, 240)
        XCTAssertTrue(store.allowOnBattery)
    }

    func testTimerPresets() {
        XCTAssertEqual(ProtectionTimerPreset.fifteenMinutes.rawValue, 15)
        XCTAssertEqual(ProtectionTimerPreset.thirtyMinutes.rawValue, 30)
        XCTAssertEqual(ProtectionTimerPreset.fortyFiveMinutes.rawValue, 45)
        XCTAssertEqual(ProtectionTimerPreset.oneHour.rawValue, 60)
        XCTAssertEqual(ProtectionTimerPreset.ninetyMinutes.rawValue, 90)
        XCTAssertEqual(ProtectionTimerPreset.twoHours.rawValue, 120)
        XCTAssertEqual(ProtectionTimerPreset.fourHours.rawValue, 240)
        XCTAssertEqual(ProtectionTimerPreset.allCases.count, 7)
    }

    func testTimerLengthDescription() {
        XCTAssertEqual(AutomationManager.describe(minutes: 15), "15 min")
        XCTAssertEqual(AutomationManager.describe(minutes: 60), "1 h")
        XCTAssertEqual(AutomationManager.describe(minutes: 90), "1 h 30 min")
        XCTAssertEqual(AutomationManager.describe(minutes: 245), "4 h 5 min")
    }

    func testTimerDescriptionsAreStable() {
        XCTAssertEqual(AutomationManager.describe(minutes: 15), "15 min")
        XCTAssertEqual(AutomationManager.describe(minutes: 90), "1 h 30 min")
    }
}

final class FormattingTests: XCTestCase {
    func testShortDurations() {
        XCTAssertEqual(DurationFormatter.short(0), "0s")
        XCTAssertEqual(DurationFormatter.short(9), "9s")
        XCTAssertEqual(DurationFormatter.short(65), "1m 5s")
        XCTAssertEqual(DurationFormatter.short(3_725), "1h 2m")
    }

    func testClockDurations() {
        XCTAssertEqual(DurationFormatter.clock(65), "1:05")
        XCTAssertEqual(DurationFormatter.clock(3_725), "1:02:05")
        XCTAssertEqual(DurationFormatter.clock(-5), "0:00")
    }

    func testCountdown() {
        XCTAssertEqual(DurationFormatter.countdown(to: Date().addingTimeInterval(-10)), "now")
        XCTAssertTrue(DurationFormatter.countdown(to: Date().addingTimeInterval(3_600))
            .hasPrefix("in 1h"))
    }
}
