import XCTest

@testable import speaktype

@MainActor
final class FocusHandoffTests: XCTestCase {
    /// Records what the handoff did; `frontmostAfterPolls` is how many poll
    /// sleeps pass before the target reports frontmost (nil = never).
    @MainActor
    private final class Recorder {
        var activations = 0
        var sleeps: [Duration] = []
        var frontmostAfterPolls: Int?
        var frontmostFromStart = false

        var pollSleeps: Int { sleeps.filter { $0 == FocusHandoff.pollInterval }.count }

        var isFrontmost: Bool {
            if frontmostFromStart { return true }
            guard activations > 0, let frontmostAfterPolls else { return false }
            return pollSleeps >= frontmostAfterPolls
        }

        func handoff() -> FocusHandoff {
            FocusHandoff(
                isFrontmost: { self.isFrontmost },
                activate: { self.activations += 1 },
                sleep: { self.sleeps.append($0) })
        }
    }

    func testAlreadyFrontmostPastesWithoutActivatingOrWaiting() async {
        let recorder = Recorder()
        recorder.frontmostFromStart = true

        let outcome = await recorder.handoff().run()

        XCTAssertEqual(outcome, .alreadyFrontmost)
        XCTAssertEqual(recorder.activations, 0)
        XCTAssertTrue(recorder.sleeps.isEmpty, "the common case must not wait at all")
    }

    func testActivatesAndStopsPollingAsSoonAsTargetIsFrontmost() async {
        let recorder = Recorder()
        recorder.frontmostAfterPolls = 3

        let outcome = await recorder.handoff().run()

        XCTAssertEqual(outcome, .becameFrontmost)
        XCTAssertEqual(recorder.activations, 1)
        XCTAssertEqual(recorder.pollSleeps, 3)
        XCTAssertEqual(recorder.sleeps.last, FocusHandoff.settle, "settles once after the switch")
        XCTAssertEqual(recorder.sleeps.count, 4)
    }

    func testFrontmostImmediatelyAfterActivationOnlySettles() async {
        let recorder = Recorder()
        recorder.frontmostAfterPolls = 0

        let outcome = await recorder.handoff().run()

        XCTAssertEqual(outcome, .becameFrontmost)
        XCTAssertEqual(recorder.sleeps, [FocusHandoff.settle])
    }

    func testGivesUpAfterHalfASecondAndStillSettles() async {
        let recorder = Recorder()
        recorder.frontmostAfterPolls = nil

        let outcome = await recorder.handoff().run()

        XCTAssertEqual(outcome, .timedOut)
        XCTAssertEqual(recorder.activations, 1)
        XCTAssertEqual(recorder.pollSleeps, FocusHandoff.maxPolls)
        XCTAssertEqual(recorder.sleeps.last, FocusHandoff.settle)
    }

    func testPollBudgetMatchesTheOldFixedWait() {
        XCTAssertEqual(
            FocusHandoff.pollInterval * FocusHandoff.maxPolls, .milliseconds(500))
    }

    func testNoTargetAppMeansNothingToWaitFor() async {
        let outcome = await FocusHandoff(target: nil).run()
        XCTAssertEqual(outcome, .alreadyFrontmost)
    }
}
