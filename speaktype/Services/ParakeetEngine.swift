import FluidAudio
import Foundation
import OSLog

/// Parakeet TDT transcription through FluidAudio (CoreML). An actor so loading
/// and decoding run off the main thread and are serialized, like
/// `WhisperCppEngine`. Observable UI state stays with `WhisperService`.
actor ParakeetEngine {
    private var manager: AsrManager?

    var isLoaded: Bool { manager != nil }

    /// Loads the model from the app's Parakeet folder. The first load on a Mac
    /// compiles the model; `ParakeetModelDownloadService` pays that at download
    /// time, so in normal use this takes about 0.1 s.
    func load() async throws {
        if manager != nil { return }
        let start = Date()
        let models = try ParakeetModelStorage.loadModels()
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        self.manager = manager
        let dt = Date().timeIntervalSince(start)
        AppLogger.transcription.info(
            "⏱️ Parakeet model loaded in \(String(format: "%.1f", dt), privacy: .public)s [compute=parakeet]"
        )
    }

    func unload() {
        manager = nil
    }

    func transcribe(audioFile: URL) async throws -> TranscriptionOutput {
        guard let manager else { throw WhisperService.TranscriptionError.notInitialized }

        let samples = Self.paddedToMinimum(try WhisperCppEngine.decodePCM(url: audioFile))
        let start = Date()
        var decoderState = TdtDecoderState.make()
        let result = try await manager.transcribe(samples, decoderState: &decoderState)
        let infer = Date().timeIntervalSince(start)
        let audioSeconds = Double(samples.count) / Double(Self.sampleRate)
        let rtf = audioSeconds > 0 ? infer / audioSeconds : 0
        AppLogger.transcription.info(
            "⏱️ Transcribed \(String(format: "%.1f", audioSeconds), privacy: .public)s audio in \(String(format: "%.2f", infer), privacy: .public)s (RTF \(String(format: "%.2f", rtf), privacy: .public)) [lang=en] [compute=parakeet]"
        )
        // The model is English-only, so "en" is a fact rather than a detection.
        return TranscriptionOutput(
            text: await WhisperService.normalizedTranscription(from: result.text),
            languageCode: "en")
    }

    static let sampleRate = 16_000

    /// FluidAudio rejects audio under 0.3 s. A one-word dictation can be that
    /// short, so pad with trailing silence instead of failing it.
    static let minimumSamples = ASRConstants.minimumRequiredSamples(forSampleRate: sampleRate)

    static func paddedToMinimum(_ samples: [Float]) -> [Float] {
        guard samples.count < minimumSamples else { return samples }
        return samples + [Float](repeating: 0, count: minimumSamples - samples.count)
    }
}
