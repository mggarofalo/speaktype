import FluidAudio
import XCTest

@testable import speaktype

private let parakeetVariant = "parakeet-tdt-0.6b-v2"

// MARK: - Engine kind and catalog

@MainActor
final class ParakeetCatalogTests: XCTestCase {
    func testEngineKindParsesItsStoredValue() {
        XCTAssertEqual(TranscriptionEngineKind(rawValue: "parakeet"), .parakeet)
        withEnginePreference("parakeet") {
            XCTAssertEqual(TranscriptionEngineSelection.current, .parakeet)
        }
    }

    func testWhisperCppStaysTheDefaultEngine() {
        XCTAssertEqual(TranscriptionEngineSelection.defaultKind, .whispercpp)
    }

    func testParakeetCatalogHoldsOnlyParakeetV2() {
        let models = AIModel.models(for: .parakeet)
        XCTAssertEqual(models.map(\.variant), [parakeetVariant])
        XCTAssertEqual(models.first?.name, "Parakeet TDT v2")
        XCTAssertEqual(models.first?.languageSupportLabel, "English-only")
    }

    func testWhisperEnginesKeepTheSameFiveModels() {
        let expected = [
            "openai_whisper-large-v3_turbo", "openai_whisper-medium", "openai_whisper-small.en",
            "openai_whisper-base.en", "openai_whisper-tiny",
        ]
        for engine in [TranscriptionEngineKind.whispercpp, .whisperkit, .mlx] {
            XCTAssertEqual(AIModel.models(for: engine).map(\.variant), expected)
        }
    }

    /// `isEnglishOnly` used to be inferred from the name; storing it must not
    /// have changed any Whisper model.
    func testWhisperEnglishOnlyStillFollowsTheVariantSuffix() {
        for model in AIModel.whisperModels {
            XCTAssertEqual(model.isEnglishOnly, model.variant.hasSuffix(".en"), model.variant)
        }
    }

    /// History rows keep the variant of whichever engine made them.
    func testVariantLookupSpansEveryEngine() {
        XCTAssertEqual(AIModel.model(for: parakeetVariant)?.name, "Parakeet TDT v2")
        XCTAssertEqual(AIModel.model(for: "openai_whisper-tiny")?.name, "Whisper Tiny")
        XCTAssertEqual(AIModel.allModels.count, 6)
    }

    func testRecommendationComesFromTheEnginesOwnCatalog() {
        XCTAssertEqual(
            AIModel.recommendedModel(forDeviceRAMGB: 16, engine: .parakeet).variant, parakeetVariant)
        XCTAssertEqual(
            AIModel.recommendedModel(forDeviceRAMGB: 2, engine: .parakeet).variant, parakeetVariant)
        XCTAssertEqual(
            AIModel.recommendedModel(forDeviceRAMGB: 4, engine: .whispercpp).variant,
            "openai_whisper-small.en")
    }

    func testParakeetSizeIsShownUnderItsEngine() {
        withEnginePreference("parakeet") {
            XCTAssertEqual(AIModel.model(for: parakeetVariant)?.displaySize, "443 MB")
        }
    }
}

// MARK: - Language

@MainActor
final class ParakeetLanguageTests: XCTestCase {
    func testParakeetIsEnglishOnlyAndAlwaysRequestsEnglish() {
        XCTAssertTrue(LanguagePreferences.isEnglishOnly(parakeetVariant))
        XCTAssertEqual(LanguagePreferences.effectiveLanguage(forModel: parakeetVariant), "en")
    }
}

// MARK: - Presence across engines

@MainActor
final class ParakeetPresenceTests: XCTestCase {
    /// Its empty GGML filename would otherwise resolve to the models folder.
    func testParakeetHasNoWhisperCppFile() {
        XCTAssertNil(WhisperCppModelStorage.modelURL(for: parakeetVariant))
        XCTAssertNil(WhisperCppModelStorage.downloadURL(for: parakeetVariant))
        XCTAssertFalse(WhisperCppModelStorage.isDownloaded(variant: parakeetVariant))
    }

    func testAModelOfAnotherEngineNeverCountsAsDownloaded() {
        let manager = ModelManager()
        withEnginePreference("whispercpp") {
            XCTAssertFalse(manager.isDownloaded(variant: parakeetVariant))
        }
        withEnginePreference("parakeet") {
            XCTAssertFalse(manager.isDownloaded(variant: "openai_whisper-tiny"))
            XCTAssertFalse(manager.isDownloaded(variant: ""))
        }
    }
}

// MARK: - Storage

@MainActor
final class ParakeetModelStorageTests: XCTestCase {
    private var base: URL!

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("parakeet-storage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: ParakeetModelStorage.modelFolderURL(base: base), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
    }

    func testModelsLiveUnderApplicationSupportSpeakTypeParakeet() {
        XCTAssertTrue(ParakeetModelStorage.baseURL.path.hasSuffix("SpeakType/parakeet"))
        XCTAssertEqual(
            ParakeetModelStorage.modelFolderURL().deletingLastPathComponent().path,
            ParakeetModelStorage.baseURL.path)
    }

    /// Files alone are not enough: the model has not been compiled yet, so the
    /// first dictation would pay for it.
    func testCompleteFilesWithoutThePreparedMarkerAreNotDownloaded() {
        XCTAssertFalse(isDownloaded(filesComplete: true))
    }

    func testPreparedMarkerWithCompleteFilesIsDownloaded() throws {
        try ParakeetModelStorage.markPrepared(base: base)
        XCTAssertTrue(isDownloaded(filesComplete: true))
    }

    func testPreparedMarkerWithMissingFilesIsNotDownloaded() throws {
        try ParakeetModelStorage.markPrepared(base: base)
        XCTAssertFalse(isDownloaded(filesComplete: false))
    }

    func testOtherVariantsAreNeverDownloaded() throws {
        try ParakeetModelStorage.markPrepared(base: base)
        XCTAssertFalse(
            ParakeetModelStorage.isDownloaded(
                variant: "openai_whisper-tiny", base: base, filesComplete: { _ in true }))
    }

    func testDeleteRemovesTheFolderAndToleratesItsAbsence() throws {
        try ParakeetModelStorage.markPrepared(base: base)
        try ParakeetModelStorage.delete(base: base)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: ParakeetModelStorage.modelFolderURL(base: base).path))
        XCTAssertFalse(isDownloaded(filesComplete: true))
        XCTAssertNoThrow(try ParakeetModelStorage.delete(base: base))
    }

    private func isDownloaded(filesComplete: Bool) -> Bool {
        ParakeetModelStorage.isDownloaded(
            variant: parakeetVariant, base: base, filesComplete: { _ in filesComplete })
    }
}

// MARK: - Engine and download progress

@MainActor
final class ParakeetEngineTests: XCTestCase {
    func testShortAudioIsPaddedWithSilenceToTheMinimum() {
        let minimum = ParakeetEngine.minimumSamples
        XCTAssertEqual(minimum, 4800, "0.3 s at 16 kHz")
        let padded = ParakeetEngine.paddedToMinimum([0.5, -0.5])
        XCTAssertEqual(padded.count, minimum)
        XCTAssertEqual(Array(padded.prefix(2)), [0.5, -0.5])
        XCTAssertTrue(padded.dropFirst(2).allSatisfy { $0 == 0 })
    }

    func testAudioAtOrAboveTheMinimumIsUntouched() {
        let samples = [Float](repeating: 0.1, count: ParakeetEngine.minimumSamples)
        XCTAssertEqual(ParakeetEngine.paddedToMinimum(samples), samples)
        let longer = samples + [0.2]
        XCTAssertEqual(ParakeetEngine.paddedToMinimum(longer), longer)
    }

    // FluidAudio reports one 0→1 run per model part (4 parts). The first run
    // also fetches every file; the later ones only compile.

    func testFirstPassShowsDownloadingAndFillsAQuarterOfTheDownloadShare() {
        var tracker = ParakeetModelDownloadService.ProgressTracker()
        let half = tracker.record(downloading(0.5))
        XCTAssertEqual(half.fraction, 0.5 / 4 * 0.9, accuracy: 0.0001)
        XCTAssertNil(half.stage)

        let compiling = tracker.record(compiling(1.0))
        XCTAssertEqual(compiling.fraction, 0.9 / 4, accuracy: 0.0001)
        XCTAssertEqual(compiling.stage, "Preparing model for this Mac…")
    }

    func testLaterPassesAdvanceTheBarAndKeepThePreparingLabel() {
        var tracker = ParakeetModelDownloadService.ProgressTracker()
        _ = tracker.record(downloading(1.0))
        // The second part restarts FluidAudio's fraction at 0.
        let restarted = tracker.record(downloading(0.0))
        XCTAssertEqual(restarted.fraction, 0.9 / 4, accuracy: 0.0001, "the bar never retreats")
        XCTAssertEqual(
            restarted.stage, "Preparing model for this Mac…",
            "every file arrived in the first pass, so this is compiling, not downloading")

        let secondDone = tracker.record(compiling(1.0))
        XCTAssertEqual(secondDone.fraction, 0.9 / 2, accuracy: 0.0001)
    }

    func testBarStaysBelowOneHundredPercentThroughEveryPassAndTheFinalLoad() {
        var tracker = ParakeetModelDownloadService.ProgressTracker()
        var last = 0.0
        // More restarts than expected must not push the bar past its share.
        for _ in 0..<6 {
            for fraction in [0.0, 0.5, 1.0] {
                let progress = tracker.record(compiling(fraction))
                XCTAssertGreaterThanOrEqual(progress.fraction, last)
                XCTAssertLessThanOrEqual(progress.fraction, 0.9 + 0.0001)
                last = progress.fraction
            }
        }
        XCTAssertEqual(last, 0.9, accuracy: 0.0001)
    }

    private func downloading(_ fraction: Double) -> DownloadProgress {
        DownloadProgress(
            fractionCompleted: fraction, phase: .downloading(completedFiles: 0, totalFiles: 1))
    }

    private func compiling(_ fraction: Double) -> DownloadProgress {
        DownloadProgress(fractionCompleted: fraction, phase: .compiling(modelName: "Encoder"))
    }
}

// MARK: - Selection across engine switches

@MainActor
final class EngineModelSelectionTests: XCTestCase {
    private let small = "openai_whisper-small.en"
    private let tiny = "openai_whisper-tiny"

    func testCurrentModelIsKeptWhenTheNewEngineCanUseIt() {
        XCTAssertEqual(
            select(current: tiny, remembered: small, engine: .whisperkit, downloaded: [tiny, small]),
            tiny)
    }

    func testRememberedModelIsRestoredWhenTheCurrentOneBelongsToAnotherEngine() {
        XCTAssertEqual(
            select(
                current: parakeetVariant, remembered: small, engine: .whispercpp,
                downloaded: [tiny, small, parakeetVariant]),
            small)
    }

    func testFirstDownloadedModelInCatalogOrderIsTheFallback() {
        XCTAssertEqual(
            select(
                current: parakeetVariant, remembered: nil, engine: .whispercpp,
                downloaded: [tiny, small]),
            small, "Small precedes Tiny in the catalog")
        XCTAssertEqual(
            select(
                current: parakeetVariant, remembered: "openai_whisper-medium", engine: .whispercpp,
                downloaded: [tiny]),
            tiny, "a remembered model that is no longer downloaded is skipped")
    }

    func testSwitchingToParakeetSelectsItsModelOnlyWhenDownloaded() {
        XCTAssertEqual(
            select(
                current: small, remembered: nil, engine: .parakeet,
                downloaded: [small, parakeetVariant]),
            parakeetVariant)
        XCTAssertEqual(
            select(current: small, remembered: nil, engine: .parakeet, downloaded: [small]), "",
            "a Whisper model must not stay selected under Parakeet")
    }

    func testNothingDownloadedClearsTheSelection() {
        XCTAssertEqual(
            select(current: "", remembered: nil, engine: .whispercpp, downloaded: []), "")
    }

    private func select(
        current: String, remembered: String?, engine: TranscriptionEngineKind,
        downloaded: Set<String>
    ) -> String {
        EngineModelSelection.selection(
            current: current, remembered: remembered, models: AIModel.models(for: engine),
            isDownloaded: downloaded.contains)
    }
}

// MARK: - Load state

@MainActor
final class ParakeetLoadStateTests: XCTestCase {
    /// Loading never downloads, and a model the Parakeet engine cannot run is
    /// not "downloaded" for it, whatever is on disk.
    func testLoadingAModelParakeetCannotRunFailsAsNotDownloaded() async {
        let service = WhisperService(engineSelector: { .parakeet })
        do {
            try await service.loadModel(variant: "openai_whisper-tiny")
            XCTFail("expected modelNotDownloaded")
        } catch WhisperService.TranscriptionError.modelNotDownloaded {
            XCTAssertFalse(service.isInitialized)
            XCTAssertFalse(service.isReadyToTranscribe(variant: "openai_whisper-tiny"))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    /// Uses the loader seam, so it covers how load state is keyed by engine,
    /// not the real Parakeet load.
    func testLoadedParakeetModelIsReadyOnlyWhileParakeetIsTheSelectedEngine() async throws {
        let route = Route()
        let service = WhisperService(
            modelLoader: { kind, _ in route.requests.append(kind) },
            engineSelector: { route.engine })

        try await service.loadModel(variant: parakeetVariant)
        XCTAssertEqual(route.requests, [.parakeet])
        XCTAssertTrue(service.isReadyToTranscribe(variant: parakeetVariant))

        route.engine = .whispercpp
        XCTAssertFalse(service.isReadyToTranscribe(variant: parakeetVariant))

        route.engine = .parakeet
        try await service.loadModel(variant: parakeetVariant)
        XCTAssertEqual(route.requests, [.parakeet], "switching back reuses the loaded model")
        XCTAssertTrue(service.isReadyToTranscribe(variant: parakeetVariant))
    }
}

@MainActor
private final class Route {
    var engine = TranscriptionEngineKind.parakeet
    var requests: [TranscriptionEngineKind] = []
}

/// Argument-domain overrides are process-local, so the test never writes the
/// engine choice into the app's real preferences.
@MainActor
private func withEnginePreference(_ value: String, assertions: () -> Void) {
    let defaults = UserDefaults.standard
    let domain = UserDefaults.argumentDomain
    let original = defaults.volatileDomain(forName: domain)
    var overrides = original
    overrides[TranscriptionEngineSelection.defaultsKey] = value
    defaults.setVolatileDomain(overrides, forName: domain)
    defer { defaults.setVolatileDomain(original, forName: domain) }
    assertions()
}
