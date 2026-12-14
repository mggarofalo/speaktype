import XCTest

@testable import speaktype

@MainActor
final class ModelPreloadTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var loaded: [String] = []
    private var logged: [String] = []

    override func setUp() async throws {
        suiteName = "ModelPreloadTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        loaded = []
        logged = []
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeService(failingWith error: Error? = nil) -> WhisperService {
        WhisperService(
            modelLoader: { [unowned self] _, variant in
                self.loaded.append(variant)
                if let error { throw error }
            },
            engineSelector: { .whispercpp })
    }

    private func start(_ service: WhisperService, lifecycle: TranscriptionLifecycle? = nil)
        -> Task<Void, Never>?
    {
        ModelPreload.start(
            service: service, defaults: defaults, lifecycle: lifecycle ?? TranscriptionLifecycle()
        ) {
            [unowned self] in self.logged.append($0)
        }
    }

    func testLoadsTheSelectedModel() async {
        defaults.set("selected-variant", forKey: ModelPreload.selectedModelKey)
        let service = makeService()

        await start(service)?.value

        XCTAssertEqual(loaded, ["selected-variant"])
        XCTAssertTrue(service.isReadyToTranscribe(variant: "selected-variant"))
    }

    func testDoesNothingWhenNoModelIsSelected() {
        let service = makeService()

        XCTAssertNil(start(service))

        XCTAssertEqual(loaded, [])
        XCTAssertFalse(service.isLoading)
    }

    // The panel calls this again after the launch load; it must not reload.
    func testSecondStartReusesTheLoadedModel() async {
        defaults.set("selected-variant", forKey: ModelPreload.selectedModelKey)
        let service = makeService()

        await start(service)?.value
        await start(service)?.value

        XCTAssertEqual(loaded, ["selected-variant"])
    }

    func testFailedLoadIsReportedAndLeavesTheModelUnloaded() async {
        struct LoadFailure: LocalizedError {
            var errorDescription: String? { "disk on fire" }
        }
        defaults.set("selected-variant", forKey: ModelPreload.selectedModelKey)
        let service = makeService(failingWith: LoadFailure())

        await start(service)?.value

        XCTAssertEqual(loaded, ["selected-variant"])
        XCTAssertFalse(service.isReadyToTranscribe(variant: "selected-variant"))
        XCTAssertEqual(logged.last, "Model preload failed: disk on fire")
    }

    func testDoesNotStartWhileTheAppIsQuitting() {
        defaults.set("selected-variant", forKey: ModelPreload.selectedModelKey)
        let lifecycle = TranscriptionLifecycle()
        XCTAssertTrue(lifecycle.beginTermination())

        XCTAssertNil(start(makeService(), lifecycle: lifecycle))

        XCTAssertEqual(loaded, [])
    }
}
