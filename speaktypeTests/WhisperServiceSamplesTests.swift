import XCTest

@testable import speaktype

@MainActor
final class WhisperServiceSamplesTests: XCTestCase {
    private func loadedService(engine: TranscriptionEngineKind) async throws -> WhisperService {
        let service = WhisperService(modelLoader: { _, _ in }, engineSelector: { engine })
        try await service.loadModel(variant: "test-variant")
        return service
    }

    func testOnlyWhisperCppAcceptsCapturedSamples() {
        XCTAssertTrue(
            WhisperService(modelLoader: { _, _ in }, engineSelector: { .whispercpp })
                .acceptsCapturedSamples)
        XCTAssertFalse(
            WhisperService(modelLoader: { _, _ in }, engineSelector: { .whisperkit })
                .acceptsCapturedSamples)
    }

    func testSamplesBeforeAnyModelIsLoadedThrowNotInitialized() async {
        let service = WhisperService(modelLoader: { _, _ in }, engineSelector: { .whispercpp })
        do {
            _ = try await service.transcribe(samples: [Float](repeating: 0, count: 16_000))
            XCTFail("expected notInitialized")
        } catch {
            XCTAssertEqual(
                error as? WhisperService.TranscriptionError, .notInitialized)
        }
    }

    /// In-memory audio must never be routed to WhisperKit, which reads files.
    func testSamplesWithWhisperKitActiveThrowNotInitialized() async throws {
        let service = try await loadedService(engine: .whisperkit)
        do {
            _ = try await service.transcribe(samples: [Float](repeating: 0, count: 16_000))
            XCTFail("expected notInitialized")
        } catch {
            XCTAssertEqual(
                error as? WhisperService.TranscriptionError, .notInitialized)
        }
    }

    /// A tap on the hotkey: under 0.1 s is reported as silence without ever
    /// reaching the engine (which, with the test loader, has no model).
    func testLessThanATenthOfASecondIsAnEmptyTranscript() async throws {
        let service = try await loadedService(engine: .whispercpp)

        let text = try await service.transcribe(
            samples: [Float](repeating: 0.1, count: WhisperService.minimumSampleCount - 1))

        XCTAssertEqual(text, "")
        XCTAssertFalse(service.isTranscribing)
    }

    func testMinimumIsATenthOfASecondAt16kHz() {
        XCTAssertEqual(WhisperService.minimumSampleCount, 1_600)
    }
}
