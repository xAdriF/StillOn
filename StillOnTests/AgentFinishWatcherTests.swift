import XCTest
@testable import StillOn

final class AgentFinishWatcherTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private let grace: TimeInterval = 300

    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    func testNeverEndsBeforeAnAgentHasWorked() {
        var watcher = AgentFinishWatcher()
        // Protection turned on before the agent starts: hours of quiet are fine.
        XCTAssertFalse(watcher.update(busy: false, now: at(0), grace: grace))
        XCTAssertFalse(watcher.update(busy: false, now: at(3 * 3600), grace: grace))
        XCTAssertNil(watcher.deadline(grace: grace))
    }

    func testEndsAfterTheGracePeriod() {
        var watcher = AgentFinishWatcher()
        XCTAssertFalse(watcher.update(busy: true, now: at(0), grace: grace))
        XCTAssertFalse(watcher.update(busy: false, now: at(10), grace: grace))
        XCTAssertEqual(watcher.deadline(grace: grace), at(310))
        XCTAssertFalse(watcher.update(busy: false, now: at(309), grace: grace))
        XCTAssertTrue(watcher.update(busy: false, now: at(310), grace: grace))
    }

    func testNewWorkCancelsTheCountdown() {
        var watcher = AgentFinishWatcher()
        _ = watcher.update(busy: true, now: at(0), grace: grace)
        _ = watcher.update(busy: false, now: at(10), grace: grace)
        XCTAssertFalse(watcher.update(busy: true, now: at(200), grace: grace))
        XCTAssertNil(watcher.deadline(grace: grace))
        // The countdown restarts from the next quiet moment.
        XCTAssertFalse(watcher.update(busy: false, now: at(400), grace: grace))
        XCTAssertFalse(watcher.update(busy: false, now: at(650), grace: grace))
        XCTAssertTrue(watcher.update(busy: false, now: at(700), grace: grace))
    }

    func testResetForgetsThePreviousSession() {
        var watcher = AgentFinishWatcher()
        _ = watcher.update(busy: true, now: at(0), grace: grace)
        _ = watcher.update(busy: false, now: at(10), grace: grace)
        watcher.reset()
        XCTAssertFalse(watcher.sawBusyAgent)
        XCTAssertFalse(watcher.update(busy: false, now: at(1_000), grace: grace))
    }
}
