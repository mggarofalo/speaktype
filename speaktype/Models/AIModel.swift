import SwiftUI

struct AIModel: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let variant: String
    /// Whether the model can only emit English. A fact about the model, kept
    /// with it, so the language UI never has to infer it from a name.
    let isEnglishOnly: Bool
    let details: String
    let rating: String
    let size: String
    let speed: Double  // Score relative to 10
    let accuracy: Double  // Score relative to 10
    let expectedSizeBytes: Int64  // Minimum expected size in bytes for validation (WhisperKit/CoreML)
    let minimumRAMGB: Int  // Minimum device RAM in GB for reliable loading
    let ggmlFilename: String  // whisper.cpp GGML weights filename (HuggingFace ggerganov/whisper.cpp)
    let ggmlExpectedSizeBytes: Int64  // Minimum expected GGML file size in bytes for validation
    let ggmlSize: String  // Human-readable GGML download size; differs from `size` on small models

    var languageSupportLabel: String {
        isEnglishOnly ? "English-only" : "Multilingual"
    }

    /// Download size for the engine actually in use. `size` describes the
    /// CoreML tree; the whisper.cpp default fetches a GGML file that is roughly
    /// twice as large for the smaller models, so showing `size` there
    /// understated the download by 2×.
    var displaySize: String {
        switch TranscriptionEngineSelection.current {
        case .whispercpp: return ggmlSize
        case .whisperkit, .mlx, .parakeet: return size
        }
    }

    // Speed/Accuracy based on OpenAI Whisper benchmarks (WER on LibriSpeech test-clean)
    // Speed: relative performance on Apple Silicon (10 = fastest)
    // Accuracy: based on Word Error Rate (10 = ~2% WER, 5 = ~15% WER)
    /// The Whisper models, runnable by both the whisper.cpp and WhisperKit engines.
    static let whisperModels: [AIModel] = [
        AIModel(
            name: "Whisper Large v3 Turbo",
            variant: "openai_whisper-large-v3_turbo",
            isEnglishOnly: false,
            details: "Multilingual • Best Accuracy • Optimized",
            rating: "Excellent",
            size: "1.6 GB",
            speed: 7.0,  // Optimized but still large
            accuracy: 9.5,  // ~4% WER
            expectedSizeBytes: 1_400_000_000,
            minimumRAMGB: 8,
            ggmlFilename: "ggml-large-v3-turbo.bin",
            ggmlExpectedSizeBytes: 1_500_000_000,
            ggmlSize: "1.6 GB"
        ),
        AIModel(
            name: "Whisper Medium",
            variant: "openai_whisper-medium",
            isEnglishOnly: false,
            details: "Multilingual • Balanced",
            rating: "Great",
            size: "1.5 GB",
            speed: 5.5,  // Slower due to size
            accuracy: 8.9,  // ~6% WER
            expectedSizeBytes: 1_300_000_000,
            minimumRAMGB: 8,
            ggmlFilename: "ggml-medium.bin",
            ggmlExpectedSizeBytes: 1_400_000_000,
            ggmlSize: "1.5 GB"
        ),
        AIModel(
            name: "Whisper Small",
            variant: "openai_whisper-small.en",
            isEnglishOnly: true,
            details: "English-only • Great Balance",
            rating: "Recommended",
            size: "244 MB",
            speed: 8.0,  // Fast for its accuracy
            accuracy: 8.5,  // ~5% WER (English)
            expectedSizeBytes: 200_000_000,
            minimumRAMGB: 4,
            ggmlFilename: "ggml-small.en.bin",
            ggmlExpectedSizeBytes: 460_000_000,
            ggmlSize: "488 MB"
        ),
        AIModel(
            name: "Whisper Base",
            variant: "openai_whisper-base.en",
            isEnglishOnly: true,
            details: "English-only • Fast & Light",
            rating: "Good",
            size: "74 MB",
            speed: 9.0,  // Very fast
            accuracy: 7.5,  // ~7% WER (English)
            expectedSizeBytes: 70_000_000,
            minimumRAMGB: 2,
            ggmlFilename: "ggml-base.en.bin",
            ggmlExpectedSizeBytes: 140_000_000,
            ggmlSize: "148 MB"
        ),
        AIModel(
            name: "Whisper Tiny",
            variant: "openai_whisper-tiny",
            isEnglishOnly: false,
            details: "Multilingual • Fastest",
            rating: "Basic",
            size: "39 MB",
            speed: 9.5,  // Fastest
            accuracy: 6.0,  // ~12% WER
            expectedSizeBytes: 30_000_000,
            minimumRAMGB: 2,
            ggmlFilename: "ggml-tiny.bin",
            ggmlExpectedSizeBytes: 74_000_000,
            ggmlSize: "78 MB"
        ),
    ]

    /// The models only the Parakeet engine runs. Speed and accuracy are on the
    /// same 10-point scale as the Whisper entries, from measurements on real
    /// English speech: faster than every Whisper model here and at least as
    /// accurate as Large v3 Turbo. The Whisper-specific fields are unused.
    static let parakeetModels: [AIModel] = [
        AIModel(
            name: "Parakeet TDT v2",
            variant: ParakeetModelStorage.variant,
            isEnglishOnly: true,
            details: "English-only • Fastest • NVIDIA Parakeet 0.6B",
            rating: "Excellent",
            size: "443 MB",
            speed: 10.0,
            accuracy: 9.5,
            expectedSizeBytes: 400_000_000,
            minimumRAMGB: 4,
            ggmlFilename: "",
            ggmlExpectedSizeBytes: 0,
            ggmlSize: "443 MB"
        )
    ]

    /// The models `engine` can run, in the order the picker lists them.
    static func models(for engine: TranscriptionEngineKind) -> [AIModel] {
        switch engine {
        case .whispercpp, .whisperkit, .mlx: return whisperModels
        case .parakeet: return parakeetModels
        }
    }

    /// Every model of every engine, for looking a variant up by id (history
    /// rows keep the variant of whichever engine transcribed them).
    static var allModels: [AIModel] { whisperModels + parakeetModels }

    /// Returns the expected minimum size for a given model variant
    static func expectedSize(for variant: String) -> Int64 {
        return model(for: variant)?.expectedSizeBytes ?? 50_000_000
    }

    /// Looks up a model by its canonical variant id.
    static func model(for variant: String) -> AIModel? {
        allModels.first(where: { $0.variant == variant })
    }

    /// Returns the best model of `engine` recommended for this device's RAM
    static func recommendedModel(
        forDeviceRAMGB ram: Int,
        engine: TranscriptionEngineKind = TranscriptionEngineSelection.current
    ) -> AIModel {
        let models = models(for: engine)
        // Find the best (highest accuracy) model that fits in the device's RAM
        return models.first(where: { ram >= $0.minimumRAMGB })
            ?? models.last!  // Fallback to smallest
    }

    /// Returns a warning string if this model may not work well on the device, nil otherwise
    func ramWarning(deviceRAMGB: Int) -> String? {
        guard deviceRAMGB < minimumRAMGB else { return nil }
        return "Requires \(minimumRAMGB)GB+ RAM — your Mac has \(deviceRAMGB)GB"
    }
}
