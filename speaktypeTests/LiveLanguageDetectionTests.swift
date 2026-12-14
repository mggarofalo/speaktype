import XCTest

@testable import speaktype

final class SpeechMeterTests: XCTestCase {
    /// A 220 Hz tone at the given peak amplitude: steady energy, like a vowel.
    private func tone(seconds: Double, amplitude: Float = 0.2) -> [Float] {
        (0..<Int(seconds * SpeechMeter.sampleRate)).map {
            amplitude * sin(2 * .pi * 220 * Float($0) / Float(SpeechMeter.sampleRate))
        }
    }

    private func silence(seconds: Double) -> [Float] {
        [Float](repeating: 0, count: Int(seconds * SpeechMeter.sampleRate))
    }

    func testSilenceIsNotSpeech() {
        var meter = SpeechMeter()
        meter.append(silence(seconds: 2))
        XCTAssertEqual(meter.speechSeconds, 0)
        XCTAssertEqual(meter.audioSeconds, 2, accuracy: 0.001)
    }

    func testLoudAudioCountsAfterTheConfirmingFrames() {
        var meter = SpeechMeter()
        meter.append(tone(seconds: 1))
        // The first two frames of a run only confirm it: 50 frames, 48 counted.
        XCTAssertEqual(meter.speechSeconds, 0.96, accuracy: 0.001)
    }

    func testAShortClickIsNotSpeech() {
        var meter = SpeechMeter()
        meter.append(silence(seconds: 0.5))
        meter.append(tone(seconds: 0.04, amplitude: 0.9))  // two frames
        meter.append(silence(seconds: 0.5))
        XCTAssertEqual(meter.speechSeconds, 0)
    }

    func testQuietRoomNoiseIsNotSpeech() {
        var meter = SpeechMeter()
        meter.append(tone(seconds: 2, amplitude: 0.001))  // about -63 dBFS
        XCTAssertEqual(meter.speechSeconds, 0)
    }

    func testChunkSizeDoesNotChangeTheCount() {
        let audio = silence(seconds: 0.3) + tone(seconds: 0.7) + silence(seconds: 0.2)
        var whole = SpeechMeter()
        whole.append(audio)

        var pieces = SpeechMeter()
        var start = 0
        // 441 is not a multiple of the frame length, so frames straddle chunks.
        while start < audio.count {
            let end = min(audio.count, start + 441)
            pieces.append(Array(audio[start..<end]))
            start = end
        }
        XCTAssertEqual(pieces, whole)
        XCTAssertGreaterThan(whole.speechSeconds, 0.6)
    }
}

final class LanguageDetectionPolicyTests: XCTestCase {
    private func guess(_ code: String, _ probability: Float) -> LanguageGuess {
        LanguageGuess(languageCode: code, probability: probability)
    }

    func testWaitsForEnoughSpeech() {
        var policy = LanguageDetectionPolicy()
        XCTAssertFalse(policy.heard(speechSeconds: 1.49, audioSeconds: 3))
        XCTAssertEqual(policy.state, .listening)
        XCTAssertNil(policy.pinnedLanguage)
    }

    func testAsksForDetectionExactlyOnce() {
        var policy = LanguageDetectionPolicy()
        XCTAssertTrue(policy.heard(speechSeconds: 1.5, audioSeconds: 2))
        XCTAssertEqual(policy.state, .detecting)
        XCTAssertFalse(policy.heard(speechSeconds: 4, audioSeconds: 5))
    }

    func testConfidentGuessIsPinned() {
        var policy = LanguageDetectionPolicy()
        _ = policy.heard(speechSeconds: 1.5, audioSeconds: 2)
        policy.finished(guess("de", 0.5))
        XCTAssertEqual(policy.pinnedLanguage, "de")
    }

    func testDoubtfulGuessFallsBackToAutoDetect() {
        var policy = LanguageDetectionPolicy()
        _ = policy.heard(speechSeconds: 1.5, audioSeconds: 2)
        policy.finished(guess("nn", 0.49))
        XCTAssertEqual(policy.state, .autoDetect)
        XCTAssertNil(policy.pinnedLanguage)
    }

    func testFailedDetectionFallsBackToAutoDetect() {
        var policy = LanguageDetectionPolicy()
        _ = policy.heard(speechSeconds: 1.5, audioSeconds: 2)
        policy.finished(nil)
        XCTAssertEqual(policy.state, .autoDetect)
    }

    func testMostlySilentAudioGivesUpAfterThirtySeconds() {
        var policy = LanguageDetectionPolicy()
        XCTAssertFalse(policy.heard(speechSeconds: 0.8, audioSeconds: 30))
        XCTAssertEqual(policy.state, .autoDetect)
        // Speech arriving later does not restart it.
        XCTAssertFalse(policy.heard(speechSeconds: 5, audioSeconds: 40))
    }

    func testAnAnswerNobodyAskedForIsIgnored() {
        var policy = LanguageDetectionPolicy()
        policy.finished(guess("fr", 0.99))
        XCTAssertEqual(policy.state, .listening)
    }

    func testThePinIsFinal() {
        var policy = LanguageDetectionPolicy()
        _ = policy.heard(speechSeconds: 1.5, audioSeconds: 2)
        policy.finished(guess("fr", 0.99))
        policy.finished(guess("es", 0.99))
        XCTAssertEqual(policy.pinnedLanguage, "fr")
    }
}

final class LiveLanguageDetectorTests: XCTestCase {
    /// Records what the detector asked the engine, and answers with `guess`.
    private actor Engine {
        private(set) var requests: [Int] = []
        let guess: LanguageGuess?
        init(guess: LanguageGuess?) { self.guess = guess }
        func detect(_ samples: [Float]) -> LanguageGuess? {
            requests.append(samples.count)
            return guess
        }
    }

    private func detector(_ engine: Engine) -> LiveLanguageDetector {
        LiveLanguageDetector { await engine.detect($0) }
    }

    private func speech(seconds: Double) -> [Float] {
        (0..<Int(seconds * SpeechMeter.sampleRate)).map {
            0.2 * sin(2 * .pi * 220 * Float($0) / Float(SpeechMeter.sampleRate))
        }
    }

    /// Feeds audio the way capture does: in 100 ms buffers.
    private func feed(_ detector: LiveLanguageDetector, _ audio: [Float]) {
        var start = 0
        while start < audio.count {
            let end = min(audio.count, start + 1600)
            detector.append(Array(audio[start..<end]))
            start = end
        }
    }

    func testPinsTheLanguageDetectedDuringRecording() async {
        let engine = Engine(guess: LanguageGuess(languageCode: "ja", probability: 0.98))
        let detector = detector(engine)
        feed(detector, speech(seconds: 4))

        let language = await detector.finish()
        let requests = await engine.requests

        XCTAssertEqual(language, "ja")
        // One detection, on the audio up to the buffer that reached 1.5 s of
        // speech (1.6 s of audio: two frames confirm the run).
        XCTAssertEqual(requests, [25_600])
    }

    func testShortDictationIsLeftToAutoDetect() async {
        let engine = Engine(guess: LanguageGuess(languageCode: "en", probability: 1))
        let detector = detector(engine)
        feed(detector, speech(seconds: 1.2))

        let language = await detector.finish()
        let requests = await engine.requests

        XCTAssertNil(language)
        XCTAssertEqual(requests, [])
    }

    func testDoubtfulGuessIsLeftToAutoDetect() async {
        let engine = Engine(guess: LanguageGuess(languageCode: "cy", probability: 0.3))
        let detector = detector(engine)
        feed(detector, speech(seconds: 3))

        let language = await detector.finish()
        XCTAssertNil(language)
    }

    func testEngineWithoutAnAnswerIsLeftToAutoDetect() async {
        let engine = Engine(guess: nil)
        let detector = detector(engine)
        feed(detector, speech(seconds: 3))

        let language = await detector.finish()
        XCTAssertNil(language)
    }

    func testFollowsAGrowingRecording() async {
        let engine = Engine(guess: LanguageGuess(languageCode: "fr", probability: 0.95))
        let detector = detector(engine)
        let recording = speech(seconds: 3)

        // Each poll finds another 0.5 s captured.
        detector.follow(every: .milliseconds(1)) { from in
            Array(recording[from..<min(recording.count, from + 8000)])
        }
        while await engine.requests.isEmpty { await Task.yield() }

        let language = await detector.finish()
        let requests = await engine.requests

        XCTAssertEqual(language, "fr")
        XCTAssertEqual(requests, [32_000])
    }

    func testFinishStopsFollowingARecordingWithTooLittleSpeech() async {
        let engine = Engine(guess: LanguageGuess(languageCode: "fr", probability: 0.95))
        let detector = detector(engine)
        let recording = speech(seconds: 1)

        detector.follow(every: .milliseconds(1)) { from in Array(recording[from...]) }

        let language = await detector.finish()
        let requests = await engine.requests

        XCTAssertNil(language)
        XCTAssertEqual(requests, [])
    }

    func testFinishWaitsForADetectionStillRunning() async {
        let gate = AsyncStream<Void>.makeStream()
        let detector = LiveLanguageDetector { _ in
            for await _ in gate.stream { break }
            return LanguageGuess(languageCode: "es", probability: 0.9)
        }
        feed(detector, speech(seconds: 2))

        async let language = detector.finish()
        gate.continuation.yield()

        let pinned = await language
        XCTAssertEqual(pinned, "es")
    }
}
