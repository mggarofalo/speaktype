import XCTest

@testable import speaktype

@MainActor
final class FlowLogTests: XCTestCase {
    func testLineCarriesWallClockAndMillisecondUptime() {
        let line = MiniRecorderView.flowLogLine(
            "stopAndTranscribe called", date: Date(timeIntervalSince1970: 0), uptime: 1000.25)

        XCTAssertEqual(
            line, "[1970-01-01 00:00:00 +0000] [t=1000.250] stopAndTranscribe called\n")
    }

    func testUptimeIsRoundedToMilliseconds() {
        let line = MiniRecorderView.flowLogLine("x", date: Date(), uptime: 12.34567)
        XCTAssertTrue(line.contains("[t=12.346] x"), line)
    }
}
