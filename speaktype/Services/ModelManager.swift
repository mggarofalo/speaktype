import Combine
import Foundation

/// Engine-agnostic model-management surface shared by the WhisperKit (CoreML),
/// whisper.cpp (GGML) and Parakeet download services, so the model-picker UI is
/// reused.
protocol ModelCatalogService: AnyObject {
    var downloadProgress: [String: Double] { get }
    var isDownloading: [String: Bool] { get }
    var downloadError: [String: String] { get }
    /// What a download is doing when "Downloading" is not the whole story
    /// (Parakeet compiles the model after fetching it). Empty for engines
    /// whose downloads have a single step.
    var downloadStage: [String: String] { get }

    func refreshDownloadedModels() async
    func downloadModel(variant: String)
    func deleteModel(variant: String) async -> String
    func cancelDownload(for variant: String)
}

extension ModelCatalogService {
    var downloadStage: [String: String] { [:] }
}

/// Single ObservableObject the model-picker views observe. Forwards to whichever
/// engine's catalog service is active (per `transcriptionEngine`), and re-emits
/// either child's changes so the UI reflects per-engine download state.
class ModelManager: ObservableObject {
    static let shared = ModelManager()

    let ggml = GgmlModelDownloadService.shared
    let parakeet = ParakeetModelDownloadService.shared

    private var whisperKitStorage: ModelDownloadService?
    private var cancellables = Set<AnyCancellable>()

    init() {
        observe(ggml)
        observe(parakeet)
    }

    nonisolated deinit {}

    /// The CoreML catalog is expensive to construct because it owns the
    /// WhisperKit cache. Keep it out of the default whisper.cpp launch path and
    /// create it only if the user selects WhisperKit.
    var whisperKit: ModelDownloadService {
        if let whisperKitStorage { return whisperKitStorage }

        let service = ModelDownloadService.shared
        whisperKitStorage = service
        observe(service)
        return service
    }

    private func observe(_ service: some ObservableObject) {
        service.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    /// The catalog service for the currently selected engine.
    var active: any ModelCatalogService {
        switch TranscriptionEngineSelection.current {
        case .whispercpp: return ggml
        case .whisperkit, .mlx: return whisperKit
        case .parakeet: return parakeet
        }
    }

    var downloadProgress: [String: Double] { active.downloadProgress }
    var isDownloading: [String: Bool] { active.isDownloading }
    var downloadError: [String: String] { active.downloadError }
    var downloadStage: [String: String] { active.downloadStage }

    /// whisper.cpp checks its single model files directly. WhisperKit builds an
    /// asynchronous inventory the first time its lazy catalog is used.
    var isActiveInventoryReady: Bool {
        switch TranscriptionEngineSelection.current {
        case .whispercpp, .parakeet: return true
        case .whisperkit, .mlx: return whisperKit.isInventoryReady
        }
    }

    func ensureActiveInventoryReady() async {
        switch TranscriptionEngineSelection.current {
        case .whispercpp, .mlx, .parakeet: return
        case .whisperkit: await whisperKit.ensureInventoryReady()
        }
    }

    /// Whether `variant` is present on disk for the *currently selected* engine.
    ///
    /// Always go through this rather than reading `ModelDownloadService.shared`
    /// directly: that service only ever knows about CoreML models, so on the
    /// whisper.cpp path (the default) it reports every model as missing.
    ///
    /// The whisper.cpp side hits storage instead of the published progress map,
    /// which is populated by an async refresh and is therefore empty during the
    /// window right after launch.
    func isDownloaded(variant: String) -> Bool {
        // A model of another engine is never "downloaded" here, whatever is
        // on disk: the selected engine could not run it.
        let engine = TranscriptionEngineSelection.current
        guard AIModel.models(for: engine).contains(where: { $0.variant == variant }) else {
            return false
        }
        switch engine {
        case .whispercpp:
            return WhisperCppModelStorage.isDownloaded(variant: variant)
        case .whisperkit, .mlx:
            return (whisperKit.downloadProgress[variant] ?? 0) >= 1.0
        case .parakeet:
            return ParakeetModelStorage.isDownloaded(variant: variant)
        }
    }

    /// Whether any model is available for the currently selected engine.
    var hasAnyDownloadedModel: Bool {
        let engine = TranscriptionEngineSelection.current
        switch engine {
        case .whispercpp, .parakeet:
            return AIModel.models(for: engine).contains { isDownloaded(variant: $0.variant) }
        case .whisperkit, .mlx:
            return whisperKit.downloadProgress.values.contains { $0 >= 1.0 }
        }
    }

    func refreshDownloadedModels() async { await active.refreshDownloadedModels() }
    func downloadModel(variant: String) { active.downloadModel(variant: variant) }
    func deleteModel(variant: String) async -> String { await active.deleteModel(variant: variant) }
    func cancelDownload(for variant: String) { active.cancelDownload(for: variant) }
}
