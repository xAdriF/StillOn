import XCTest
@testable import StillOn

final class AgentActivityResolverTests: XCTestCase {
    private func input(hasProcess: Bool = true,
                       installed: Bool = true,
                       enabled: Bool = true,
                       cpu: Double = 0,
                       processAge: TimeInterval = 120,
                       hook: HookSignal? = nil) -> AgentActivityInput {
        AgentActivityInput(enabled: enabled,
                           installed: installed,
                           hooksInstalled: hook != nil,
                           hasProcess: hasProcess,
                           processCount: hasProcess ? 1 : 0,
                           cpuPercent: cpu,
                           processAge: processAge,
                           hook: hook)
    }

    private func hook(_ state: AgentState, age: TimeInterval = 5,
                      event: String = "PreToolUse") -> HookSignal {
        HookSignal(state: state, eventName: event, age: age,
                   startedAt: Date().addingTimeInterval(-60), sessionCount: 1)
    }

    func testHookRunningIsAuthoritative() {
        let result = AgentActivityResolver.resolve(input(cpu: 0, hook: hook(.running)))
        XCTAssertEqual(result.state, .running)
        XCTAssertEqual(result.evidence, .hook)
        XCTAssertEqual(result.confidence, .verified)
    }

    func testHookWaitingForInputWinsOverCPU() {
        let result = AgentActivityResolver.resolve(input(cpu: 40, hook: hook(.waitingForInput)))
        XCTAssertEqual(result.state, .waitingForInput)
        XCTAssertEqual(result.confidence, .verified)
    }

    func testHookFinished() {
        let result = AgentActivityResolver.resolve(input(hasProcess: false,
                                                         hook: hook(.finished)))
        XCTAssertEqual(result.state, .finished)
        XCTAssertTrue(result.evidence.isAuthoritative)
    }

    func testStaleHookWithoutProcessIsNotRunning() {
        let stale = hook(.running, age: AgentActivityResolver.staleHookInterval + 60)
        let result = AgentActivityResolver.resolve(input(hasProcess: false, hook: stale))
        XCTAssertNotEqual(result.state, .running)
    }

    func testModerateCPUIsNotTreatedAsWork() {
        // node-based agents can idle at several percent; that must not keep a
        // closed Mac awake.
        let result = AgentActivityResolver.resolve(input(cpu: 6.5, processAge: 300))
        XCTAssertEqual(result.state, .idle)
    }

    func testCPUActivityIsEstimatedRunning() {
        let result = AgentActivityResolver.resolve(input(cpu: 12))
        XCTAssertEqual(result.state, .running)
        XCTAssertEqual(result.evidence, .processActivity)
        XCTAssertEqual(result.confidence, .estimated)
    }

    func testQuietProcessIsIdleNotRunning() {
        let result = AgentActivityResolver.resolve(input(cpu: 0.2, processAge: 300))
        XCTAssertEqual(result.state, .idle)
        XCTAssertNotEqual(result.confidence, .verified)
    }

    func testNewProcessIsUnknown() {
        let result = AgentActivityResolver.resolve(input(cpu: 0, processAge: 1))
        XCTAssertEqual(result.state, .unknown)
    }

    func testMissingProcessIsNotRunning() {
        let result = AgentActivityResolver.resolve(input(hasProcess: false))
        XCTAssertEqual(result.state, .notRunning)
    }

    func testDisabledIntegration() {
        let result = AgentActivityResolver.resolve(input(enabled: false))
        XCTAssertEqual(result.state, .notDetected)
    }

    func testNotInstalled() {
        let result = AgentActivityResolver.resolve(input(installed: false))
        XCTAssertEqual(result.state, .notDetected)
        XCTAssertFalse(result.detail.isEmpty)
    }

    func testWaitingForInputNeverRequiresProtection() {
        XCTAssertFalse(AgentState.waitingForInput.requiresProtection)
        XCTAssertTrue(AgentState.running.requiresProtection)
        XCTAssertFalse(AgentState.idle.requiresProtection)
        XCTAssertFalse(AgentState.unknown.requiresProtection)
    }
}
