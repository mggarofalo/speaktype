import Foundation
@_exported import whisper

public enum WhisperCPPError: Error, LocalizedError {
    case modelLoadFailed(String)
    case notInitialized
    case transcriptionFailed(Int32)

    public var errorDescription: String? {
        switch self {
        case .modelLoadFailed(let path): return "Failed to load whisper.cpp model at \(path)"
        case .notInitialized: return "whisper.cpp context is not initialized"
        case .transcriptionFailed(let code): return "whisper_full failed with code \(code)"
        }
    }
}

/// One decode's output: the raw text plus the language whisper.cpp actually
/// used. On auto-detect the code is the model's guess, which is worth surfacing
/// — a wrong guess otherwise just looks like a bad transcript.
public struct WhisperCPPResult: Sendable, Equatable {
    public let text: String
    /// ISO 639-1 code (e.g. "en"), or nil if whisper.cpp reported none.
    public let languageCode: String?

    public init(text: String, languageCode: String?) {
        self.text = text
        self.languageCode = languageCode
    }
}

/// The spoken language whisper.cpp judges most likely for a stretch of audio,
/// with the probability it gave that language.
public struct WhisperCPPLanguageGuess: Sendable, Equatable {
    /// ISO 639-1 code (e.g. "en").
    public let languageCode: String
    /// 0...1, the model's probability for `languageCode` among all languages.
    public let probability: Float

    public init(languageCode: String, probability: Float) {
        self.languageCode = languageCode
        self.probability = probability
    }
}

/// Thin Swift wrapper over the whisper.cpp C API. Isolates all C interop so the
/// app target deals only in Swift types. GPU (Metal) is on by default.
public final class WhisperCPPContext {
    private var ctx: OpaquePointer?

    public init(modelPath: String, useGPU: Bool = true) throws {
        var cparams = whisper_context_default_params()
        cparams.use_gpu = useGPU
        guard let ctx = whisper_init_from_file_with_params(modelPath, cparams) else {
            throw WhisperCPPError.modelLoadFailed(modelPath)
        }
        self.ctx = ctx
    }

    deinit {
        if let ctx { whisper_free(ctx) }
    }

    /// Builds the decode parameters. Split out from `transcribe` so tests can
    /// assert the invariants that are otherwise invisible from outside the C API.
    ///
    /// Load-bearing: `detect_language` is deliberately left at its default of
    /// false, including for auto-detect. Setting it means "detect the language
    /// and stop" — `whisper_full` returns 0 having emitted zero segments, so
    /// every dictation on the default "Auto" language came back empty and the
    /// UI reported "No speech detected". Auto-detect is requested by leaving
    /// `params.language` nil, which detects *and then transcribes*.
    public static func makeParams(
        threads: Int32, noContext: Bool, entropyThreshold: Float, temperatureIncrement: Float
    ) -> whisper_full_params {
        var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
        params.print_realtime = false
        params.print_progress = false
        params.print_timestamps = false
        params.n_threads = threads
        params.no_context = noContext
        params.entropy_thold = entropyThreshold
        params.temperature_inc = temperatureIncrement
        return params
    }

    /// Identifies the spoken language of 16 kHz mono Float PCM samples without
    /// transcribing them: one encoder pass and one decoder step. Returns nil
    /// when whisper.cpp cannot name a language.
    ///
    /// This is the same detection `whisper_full` runs when `language` is nil,
    /// so a later `transcribe` given this code skips that pass. It goes through
    /// `whisper_lang_auto_detect` directly and never through
    /// `params.detect_language` (see `makeParams`).
    ///
    /// It overwrites the context's mel spectrogram, so it must not run
    /// concurrently with `transcribe` on the same context.
    public func detectLanguage(samples: [Float], threads: Int32) throws
        -> WhisperCPPLanguageGuess?
    {
        guard let ctx else { throw WhisperCPPError.notInitialized }

        let melStatus = samples.withUnsafeBufferPointer { buf in
            whisper_pcm_to_mel(ctx, buf.baseAddress, Int32(buf.count), threads)
        }
        guard melStatus == 0 else { throw WhisperCPPError.transcriptionFailed(melStatus) }

        var probabilities = [Float](repeating: 0, count: Int(whisper_lang_max_id()) + 1)
        let langId = whisper_lang_auto_detect(ctx, 0, threads, &probabilities)
        guard langId >= 0, Int(langId) < probabilities.count,
            let cstr = whisper_lang_str(langId)
        else { return nil }
        return WhisperCPPLanguageGuess(
            languageCode: String(cString: cstr), probability: probabilities[Int(langId)])
    }

    /// Transcribe 16 kHz mono Float PCM samples (range -1...1).
    /// `language` is an ISO code (e.g. "en") or nil for auto-detect.
    /// `initialPrompt` biases decoding toward given spellings (custom vocabulary).
    ///
    /// Loop resistance. A 146s dictation degenerated into "…run the application"
    /// repeated to the end; `entropyThreshold = 3.0` (up from whisper.cpp's 2.4
    /// default) is what fixes it — empirically: 21× repeated 5-gram → 1×, while
    /// a normal short clip transcribes byte-identically to the 2.4 default.
    ///
    /// `entropyThreshold` + `temperatureIncrement` drive whisper.cpp's built-in
    /// anti-repetition fallback: a segment whose token entropy falls below the
    /// threshold (the signature of a loop) is re-decoded at a higher temperature
    /// instead of being emitted. Only low-entropy segments are affected, so
    /// raising the bar to 3.0 catches loops without disturbing normal speech.
    ///
    /// `noContext` is left at whisper.cpp's default (false) — in validation it
    /// made no difference to the loop (window context wasn't the cause), and
    /// keeping context preserves cross-window coherence on long clips. The knobs
    /// are exposed (with the production defaults) only so tests can sweep them.
    public func transcribe(
        samples: [Float], language: String?, initialPrompt: String?, threads: Int32,
        noContext: Bool = false, entropyThreshold: Float = 3.0, temperatureIncrement: Float = 0.2
    ) throws -> WhisperCPPResult {
        guard let ctx else { throw WhisperCPPError.notInitialized }

        var params = Self.makeParams(
            threads: threads, noContext: noContext, entropyThreshold: entropyThreshold,
            temperatureIncrement: temperatureIncrement)

        // language and initial_prompt are borrowed C strings that must stay alive
        // across the whisper_full call, so bind them via nested withCString.
        func run(langPtr: UnsafePointer<CChar>?, promptPtr: UnsafePointer<CChar>?) throws
            -> WhisperCPPResult
        {
            params.language = langPtr
            params.initial_prompt = promptPtr
            let ret = samples.withUnsafeBufferPointer { buf in
                whisper_full(ctx, params, buf.baseAddress, Int32(buf.count))
            }
            guard ret == 0 else { throw WhisperCPPError.transcriptionFailed(ret) }

            var text = ""
            let segments = whisper_full_n_segments(ctx)
            for i in 0..<segments {
                if let cstr = whisper_full_get_segment_text(ctx, i) {
                    text += String(cString: cstr)
                }
            }

            // The language whisper.cpp actually decoded with: the auto-detected
            // one when `language` was nil, otherwise what was requested.
            var languageCode: String?
            let langId = whisper_full_lang_id(ctx)
            if langId >= 0, let cstr = whisper_lang_str(langId) {
                languageCode = String(cString: cstr)
            }

            return WhisperCPPResult(text: text, languageCode: languageCode)
        }

        func withLanguage(_ promptPtr: UnsafePointer<CChar>?) throws -> WhisperCPPResult {
            if let language {
                return try language.withCString { try run(langPtr: $0, promptPtr: promptPtr) }
            }
            return try run(langPtr: nil, promptPtr: promptPtr)
        }

        if let initialPrompt, !initialPrompt.isEmpty {
            return try initialPrompt.withCString { try withLanguage($0) }
        }
        return try withLanguage(nil)
    }
}
