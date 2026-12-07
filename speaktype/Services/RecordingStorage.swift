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
            importedFileName(for: source.lastPathComponent))
        try fileManager.copyItem(at: source, to: destination)
        // A file Locked in Finder copies as locked, and History could then
        // never delete the copy along with its entry.
        try? fileManager.setAttributes([.immutable: false], ofItemAtPath: destination.path)
        return destination
    }

    /// File names are limited to 255 bytes; the prefix uses 46 of them.
    static let maxFileNameBytes = 255

    /// `imported-<UUID>-<original name>`, shortening the original base name on
    /// a character boundary (keeping its extension) when the whole name would
    /// be too long for the file system.
    static func importedFileName(for originalName: String, id: UUID = UUID()) -> String {
        let prefix = "imported-\(id.uuidString)-"
        let budget = maxFileNameBytes - prefix.utf8.count
        guard originalName.utf8.count > budget else { return prefix + originalName }

        let ext = (originalName as NSString).pathExtension
        let suffix = ext.isEmpty || ext.utf8.count >= budget ? "" : "." + ext
        var base = suffix.isEmpty ? originalName : (originalName as NSString).deletingPathExtension
        while !base.isEmpty, base.utf8.count + suffix.utf8.count > budget {
            base.removeLast()
        }
        return prefix + base + suffix
    }
}
