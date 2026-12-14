import Combine
import FluidAudio
import Foundation

/// Download, prepare and delete for the Parakeet model, with the same surface
/// (`ModelCatalogService`) as the Whisper download services so the model-picker
/// UI works unchanged.
///
/// A download has two steps: fetch the files, then load the model once so
/// CoreML compiles it for this Mac. Only after both does the model count as
/// downloaded (see `ParakeetModelStorage`).
class ParakeetModelDownloadService: ObservableObject, ModelCatalogService {
    static let shared = ParakeetModelDownloadService()

    nonisolated static let preparingStage = "Preparing model for this Mac…"
    /// Share of the progress bar given to FluidAudio's fetch, which compiles
    /// each part of the model as it arrives. The bar waits there during the
    /// final load and reaches 100% only when the model is ready.
    nonisolated static let downloadShare = 0.9

    @Published var downloadProgress: [String: Double] = [:]
    @Published var downloadError: [String: String] = [:]
    @Published var isDownloading: [String: Bool] = [:]
    @Published var downloadStage: [String: String] = [:]

    private var activeTask: Task<Void, Never>?
    /// Identifies the current download. A cancelled download keeps running
    /// until the CoreML load it is in returns; when it finally unwinds it must
    /// not touch the state of a download started after it.
    private var generation = 0
    private var tracker = ProgressTracker()
    private let variant = ParakeetModelStorage.variant

    init() {
        Task { @MainActor in await refreshDownloadedModels() }
    }

    // See ModelDownloadService: the project's default MainActor isolation would
    // give a main-actor deinit that crashes for non-`shared` instances under test.
    nonisolated deinit {}

    func refreshDownloadedModels() async {
        guard isDownloading[variant] != true else { return }
        downloadProgress[variant] = ParakeetModelStorage.isDownloaded(variant: variant) ? 1.0 : 0.0
    }

    func downloadModel(variant: String) {
        guard variant == self.variant, isDownloading[variant] != true else { return }
        isDownloading[variant] = true
        downloadError[variant] = nil
        downloadProgress[variant] = 0.0
        downloadStage[variant] = nil
        tracker = ProgressTracker()
        generation += 1
        let generation = generation
        // A cancelled download may still be inside a CoreML load that cannot be
        // interrupted. Let it finish and clean up before writing to the same
        // folder, or the two would fight over the files.
        let previous = activeTask

        activeTask = Task { @MainActor in
            await previous?.value

            let outcome: Result<Void, Error>
            do {
                try await Self.fetchAndPrepare { update in
                    Task { @MainActor in self.apply(update, generation: generation) }
                }
                outcome = .success(())
            } catch {
                outcome = .failure(error)
            }
            guard generation == self.generation else {
                // Cancelled. Anything this download wrote after the cancel's
                // own delete goes too; a newer download is still waiting above.
                try? ParakeetModelStorage.delete()
                return
            }

            switch outcome {
            case .success:
                downloadProgress[variant] = 1.0
            case .failure(let error):
                let wasCancelled =
                    error is CancellationError || (error as? URLError)?.code == .cancelled
                if !wasCancelled {
                    downloadError[variant] = error.localizedDescription
                }
                downloadProgress[variant] = 0.0
            }
            downloadStage[variant] = nil
            isDownloading[variant] = false
            activeTask = nil
        }
    }

    func deleteModel(variant: String) async -> String {
        guard variant == self.variant else { return "Failed to remove \(variant): unknown model" }
        do {
            try ParakeetModelStorage.delete()
            downloadProgress[variant] = 0.0
            isDownloading[variant] = false
            return "Removed \(variant)"
        } catch {
            return "Failed to remove \(variant): \(error.localizedDescription)"
        }
    }

    func cancelDownload(for variant: String) {
        guard variant == self.variant else { return }
        // Keep `activeTask`: the next download waits for it to unwind.
        activeTask?.cancel()
        generation += 1
        isDownloading[variant] = false
        downloadStage[variant] = nil
        downloadProgress[variant] = 0.0
        try? ParakeetModelStorage.delete()
    }

    private func apply(_ update: DownloadProgress, generation: Int) {
        // A late callback from a cancelled or finished download must not
        // resurrect its progress bar.
        guard generation == self.generation, isDownloading[variant] == true else { return }
        let progress = tracker.record(update)
        downloadProgress[variant] = progress.fraction
        downloadStage[variant] = progress.stage
    }

    nonisolated struct Progress: Equatable, Sendable {
        let fraction: Double
        let stage: String?
    }

    /// Turns FluidAudio's progress into one bar that only moves forward.
    ///
    /// FluidAudio fetches and compiles the model one part at a time and
    /// restarts its fraction at 0 for each part. The first part's pass also
    /// fetches every file, so later passes are compile-only. Each pass gets an
    /// equal slice of the first 90%; the final load takes the rest.
    nonisolated struct ProgressTracker: Sendable {
        /// Parts FluidAudio loads for this model: preprocessor, encoder,
        /// decoder and joint.
        static let passCount = 4

        private var pass = 0
        private var lastFraction = 0.0
        private var reported = 0.0

        mutating func record(_ update: DownloadProgress) -> Progress {
            let fraction = min(max(update.fractionCompleted, 0), 1)
            if fraction < lastFraction, pass < Self.passCount - 1 { pass += 1 }
            lastFraction = fraction

            let overall = (Double(pass) + fraction) / Double(Self.passCount) * downloadShare
            reported = max(reported, overall)

            let compiling: Bool
            if case .compiling = update.phase { compiling = true } else { compiling = false }
            // After the first pass every file is on disk: what remains is compiling.
            return Progress(fraction: reported, stage: compiling || pass > 0 ? preparingStage : nil)
        }
    }

    /// Fetches the files, then loads the model once — the same call the engine
    /// makes — and marks it prepared. FluidAudio already compiles while it
    /// fetches; the explicit load is what guarantees the engine's own load
    /// path is warm, whatever a future FluidAudio does during download.
    private nonisolated static func fetchAndPrepare(
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws {
        try Task.checkCancellation()
        try FileManager.default.createDirectory(
            at: ParakeetModelStorage.baseURL, withIntermediateDirectories: true)

        try await AsrModels.download(
            to: ParakeetModelStorage.modelFolderURL(), version: ParakeetModelStorage.version,
            progressHandler: onProgress)
        try Task.checkCancellation()

        onProgress(DownloadProgress(fractionCompleted: 1, phase: .compiling(modelName: "final load")))
        _ = try ParakeetModelStorage.loadModels()
        try Task.checkCancellation()
        try ParakeetModelStorage.markPrepared()
    }
}
