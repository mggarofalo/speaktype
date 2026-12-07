import Foundation

/// Owns where recordings live on disk: dictation recordings and copies of
/// files imported on the Transcribe Audio screen share one folder, which the
/// app keeps (it never expires recordings).
nonisolated enum RecordingStorage {
    /// `~/Library/Application Support/SpeakType/Recordings/`, created if needed.
    static func recordingsDirectory(fileManager: FileManager = .default) -> URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = appSupport
            .appendingPathComponent("SpeakType")
            .appendingPathComponent("Recordings")
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Copies `source` into `directory` as `imported-<UUID>-<original name>` and
    /// returns the copy. The UUID keeps two files with the same name apart, so
    /// an earlier history entry's audio is never replaced.
    static func importCopy(
        of source: URL,
        into directory: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(
            "imported-\(UUID().uuidString)-\(source.lastPathComponent)")
        try fileManager.copyItem(at: source, to: destination)
        return destination
    }
}
