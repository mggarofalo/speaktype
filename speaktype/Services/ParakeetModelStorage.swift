import FluidAudio
import Foundation

/// Where the Parakeet (FluidAudio / CoreML) model lives on disk and whether it
/// is ready to load, kept apart from the whisper.cpp and WhisperKit trees.
///
/// "Ready" is stricter than "files present": CoreML compiles a model the first
/// time an app loads it, which takes 10–20 s. The download service loads the
/// model once and then writes a marker, so a model counts as downloaded only
/// after that compile has been paid — never on a dictation.
nonisolated enum ParakeetModelStorage {
    /// The one model this engine runs.
    static let variant = "parakeet-tdt-0.6b-v2"
    static let version: AsrModelVersion = .v2

    /// Written into the model folder once the model has been loaded (and so
    /// compiled) on this Mac.
    static let preparedMarkerName = ".prepared"

    /// ~/Library/Application Support/SpeakType/parakeet/
    static var baseURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SpeakType/parakeet", isDirectory: true)
    }

    /// The model's folder under `base`. FluidAudio derives the repository
    /// folder from the last path component, so its own name is reused.
    static func modelFolderURL(base: URL = baseURL) -> URL {
        base.appendingPathComponent(
            AsrModels.defaultCacheDirectory(for: version).lastPathComponent, isDirectory: true)
    }

    static func preparedMarkerURL(base: URL = baseURL) -> URL {
        modelFolderURL(base: base).appendingPathComponent(preparedMarkerName)
    }

    /// Downloaded means FluidAudio finds every model file and the prepared
    /// marker exists. `filesComplete` is a seam for tests, which cannot stage
    /// real CoreML bundles.
    static func isDownloaded(
        variant: String,
        base: URL = baseURL,
        filesComplete: (URL) -> Bool = { AsrModels.modelsExist(at: $0, version: version) }
    ) -> Bool {
        guard variant == Self.variant else { return false }
        return FileManager.default.fileExists(atPath: preparedMarkerURL(base: base).path)
            && filesComplete(modelFolderURL(base: base))
    }

    /// Loads the model from disk and nothing else. FluidAudio's ordinary
    /// `load` repairs a bundle it cannot open by downloading it again; this
    /// one fails instead, so a load can never turn into a download.
    /// Both the download service (to compile) and the engine use this call,
    /// which is what makes the compile paid at download time the same one a
    /// dictation would otherwise pay.
    static func loadModels(base: URL = baseURL) throws -> AsrModels {
        try AsrModels.loadLocal(from: modelFolderURL(base: base), version: version)
    }

    static func markPrepared(base: URL = baseURL) throws {
        try Data().write(to: preparedMarkerURL(base: base))
    }

    /// Removes the model folder. Deleting a model that is not there is not an
    /// error: the user asked for it to be gone, and it is.
    static func delete(base: URL = baseURL) throws {
        let folder = modelFolderURL(base: base)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }
}
