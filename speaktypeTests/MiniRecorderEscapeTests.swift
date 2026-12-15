import XCTest

@testable import speaktype

@MainActor
final class MiniRecorderEscapeTests: XCTestCase {
    private func actionable(
        listening: Bool = false, processing: Bool = false, warmingUp: Bool = false
    ) -> Bool {
        MiniRecorderView.isEscapeActionable(
            isListening: listening, isProcessing: processing, isWarmingUp: warmingUp)
    }

    func testIdleRecorderLeavesEscapeAlone() {
        XCTAssertFalse(actionable())
    }

    func testEachDictationStateMakesEscapeActionable() {
        XCTAssertTrue(actionable(listening: true))
        XCTAssertTrue(actionable(processing: true))
        XCTAssertTrue(actionable(warmingUp: true))
    }
}
