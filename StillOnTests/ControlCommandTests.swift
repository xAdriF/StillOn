import XCTest
@testable import StillOn

final class ControlCommandTests: XCTestCase {
    func testDurations() {
        XCTAssertEqual(ControlCommand.parseDuration("90"), 90)
        XCTAssertEqual(ControlCommand.parseDuration("90m"), 90)
        XCTAssertEqual(ControlCommand.parseDuration("2h"), 120)
        XCTAssertEqual(ControlCommand.parseDuration("1h30m"), 90)
        XCTAssertEqual(ControlCommand.parseDuration("1h30"), 90)
        XCTAssertEqual(ControlCommand.parseDuration(" 2H "), 120)
        XCTAssertEqual(ControlCommand.parseDuration("24h"), 1_440)
    }

    func testInvalidDurations() {
        for text in ["", "0", "0m", "h", "m", "25h", "1441", "1.5h", "2h1h", "30m1h", "2 h", "-5", "abc", "1d"] {
            XCTAssertNil(ControlCommand.parseDuration(text), text)
        }
    }

    func testArguments() {
        XCTAssertEqual(try ControlCommand.parse(arguments: ["StillOn", "--on"]).get(), .on(minutes: nil))
        XCTAssertEqual(try ControlCommand.parse(arguments: ["StillOn", "--on", "2h"]).get(), .on(minutes: 120))
        XCTAssertEqual(try ControlCommand.parse(arguments: ["StillOn", "--off"]).get(), .off)
        XCTAssertEqual(try ControlCommand.parse(arguments: ["StillOn", "--status"]).get(), .status)
        XCTAssertEqual(ControlCommand.parse(arguments: ["StillOn", "--on", "soon"]),
                       .failure(.badDuration("soon")))
        XCTAssertEqual(ControlCommand.parse(arguments: ["StillOn"]), .failure(.noCommand))
    }

    func testWireRoundTrip() {
        for command in [ControlCommand.on(minutes: nil), .on(minutes: 45), .off, .status] {
            XCTAssertEqual(ControlCommand(wireValue: command.wireValue), command)
        }
        XCTAssertNil(ControlCommand(wireValue: "on:0"))
        XCTAssertNil(ControlCommand(wireValue: "on:99999"))
        XCTAssertNil(ControlCommand(wireValue: "reboot"))
    }

    func testReplyRoundTrip() {
        let reply = ControlReply(ok: true, isProtecting: true, message: "On.")
        XCTAssertEqual(ControlReply(userInfo: reply.userInfo), reply)
        XCTAssertNil(ControlReply(userInfo: ["ok": "1"]))
    }
}
