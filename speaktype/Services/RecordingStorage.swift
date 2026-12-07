import Foundation

/// Owns where recordings live on disk. The app keeps them; it never expires recordings.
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

}
