import Foundation

/// The language an engine judges most likely for some audio, and how sure it is.
nonisolated struct LanguageGuess: Equatable, Sendable {
    /// ISO 639-1 code (e.g. "en").
    let languageCode: String
    /// 0...1.
    let probability: Float
}

/// Counts how much of a 16 kHz mono stream is speech, with a plain energy gate.
///
/// It only has to answer "has the speaker said enough yet to identify the
/// language", so it errs toward counting too little: a 20 ms frame counts once
/// it is the third loud frame in a row, which keeps key clicks and pops out.
/// "Loud" is 12 dB above a noise floor that follows the quietest audio heard,
/// and never below -52 dBFS.
nonisolated struct SpeechMeter: Equatable, Sendable {
    static let sampleRate = 16_000.0
    static let frameLength = 320  // 20 ms
    static let framesToConfirm = 3
    static let marginAboveFloorDB: Float = 12
    static let absoluteGateDB: Float = -52

    private var partialFrame: [Float] = []
    private var noiseFloorDB: Float = -50
    private var loudRun = 0
    private var speechFrames = 0
    private var totalFrames = 0

    var speechSeconds: Double { Self.seconds(frames: speechFrames) }
    var audioSeconds: Double { Self.seconds(frames: totalFrames) }

    private static func seconds(frames: Int) -> Double {
        Double(frames * frameLength) / sampleRate
    }

    mutating func append(_ samples: [Float]) {
        partialFrame.append(contentsOf: samples)
        var start = 0
        while start + Self.frameLength <= partialFrame.count {
            measure(partialFrame[start..<(start + Self.frameLength)])
            start += Self.frameLength
        }
        partialFrame.removeFirst(start)
    }

    private mutating func measure(_ frame: ArraySlice<Float>) {
        let energy = frame.reduce(Float(0)) { $0 + $1 * $1 } / Float(Self.frameLength)
        let levelDB = max(-100, 10 * log10(energy + 1e-12))
        // Drop to a quieter level at once; creep up slowly so speech does not
        // become the floor.
        if levelDB < noiseFloorDB {
            noiseFloorDB = max(levelDB, -80)
        } else {
            noiseFloorDB += 0.02
        }
        let isLoud = levelDB > max(noiseFloorDB + Self.marginAboveFloorDB, Self.absoluteGateDB)
        loudRun = isLoud ? loudRun + 1 : 0
        if loudRun >= Self.framesToConfirm { speechFrames += 1 }
        totalFrames += 1
    }
}

/// Decides, for one dictation on "Auto-detect", when to ask the engine which
/// language is being spoken and whether to trust the answer.
///
/// Auto-detect costs an extra encoder pass. Left to the decode at key-up, that
/// pass is time the user waits for (about half a second on large-v3-turbo).
/// Run once while they are still speaking, it costs them nothing, and the
/// decode at key-up is then given the language outright.
///
/// Every doubtful case ends in `.autoDetect`, which means "decode exactly as
/// before": too little speech, a detection that failed, or a low-confidence
/// guess.
nonisolated struct LanguageDetectionPolicy: Equatable, Sendable {
    /// Speech needed before detecting. Shorter prefixes identified the language
    /// less confidently in testing (0.59 at 0.5 s against 0.87 or more at 1.5 s).
    static let minimumSpeechSeconds = 1.5
    /// whisper.cpp's own auto-detect looks at the first 30 s only. If that much
    /// audio holds too little speech, leave the decision to the decode.
    static let maximumAudioSeconds = 30.0
    /// A guess below this is not pinned.
    static let minimumProbability: Float = 0.5

    enum State: Equatable, Sendable {
        /// Not enough speech yet.
        case listening
        /// The engine has been asked; no answer yet.
        case detecting
        /// Decode with this language.
        case pinned(String)
        /// Decode with auto-detect, as if this policy did not exist.
        case autoDetect
    }

    private(set) var state: State = .listening

    /// Report the audio captured so far. Returns true exactly once, when the
    /// caller should start a detection on that audio.
    mutating func heard(speechSeconds: Double, audioSeconds: Double) -> Bool {
        guard state == .listening else { return false }
        if speechSeconds >= Self.minimumSpeechSeconds {
            state = .detecting
            return true
        }
        if audioSeconds >= Self.maximumAudioSeconds { state = .autoDetect }
        return false
    }

    /// Report the engine's answer; nil when it had none or failed.
    mutating func finished(_ guess: LanguageGuess?) {
        guard state == .detecting else { return }
        if let guess, guess.probability >= Self.minimumProbability {
            state = .pinned(guess.languageCode)
        } else {
            state = .autoDetect
        }
    }

    /// The language to decode with, or nil for auto-detect.
    var pinnedLanguage: String? {
        if case .pinned(let code) = state { return code }
        return nil
    }
}

/// Runs `LanguageDetectionPolicy` over one dictation's live audio.
///
/// It takes each new stretch of 16 kHz mono samples through `append`, or reads
/// them itself from a growing buffer with `follow`; `finish` is called once at
/// key-up. The detector keeps its own copy of the audio only until the
/// detection starts, so its memory is bounded by
/// `LanguageDetectionPolicy.maximumAudioSeconds`.
nonisolated final class LiveLanguageDetector: @unchecked Sendable {
    typealias Detect = @Sendable ([Float]) async -> LanguageGuess?

    private let detect: Detect
    private let lock = NSLock()
    private var policy = LanguageDetectionPolicy()
    private var meter = SpeechMeter()
    private var samples: [Float] = []
    private var detection: Task<Void, Never>?
    private var following: Task<Void, Never>?

    init(detect: @escaping Detect) {
        self.detect = detect
    }

    /// A dictation that is cancelled never calls `finish`.
    deinit {
        following?.cancel()
    }

    /// Reads a recording's samples as they arrive, until the policy has heard
    /// enough or `finish` is called. `samplesFrom(n)` returns the samples
    /// captured so far from index `n` on.
    func follow(
        every interval: Duration = .milliseconds(100),
        samplesFrom: @escaping @Sendable (Int) -> [Float]
    ) {
        let task = Task { [weak self] in
            var read = 0
            while !Task.isCancelled, let self, self.isListening {
                let chunk = samplesFrom(read)
                read += chunk.count
                self.append(chunk)
                try? await Task.sleep(for: interval)
            }
        }
        lock.withLock { following = task }
    }

    private var isListening: Bool {
        lock.withLock { policy.state == .listening }
    }

    func append(_ chunk: [Float]) {
        lock.withLock {
            guard policy.state == .listening else { return }
            samples.append(contentsOf: chunk)
            meter.append(chunk)
            let shouldDetect = policy.heard(
                speechSeconds: meter.speechSeconds, audioSeconds: meter.audioSeconds)
            guard shouldDetect || policy.state != .listening else { return }
            let captured = samples
            samples = []
            guard shouldDetect else { return }
            detection = Task { [detect, weak self] in
                let guess = await detect(captured)
                self?.lock.withLock { self?.policy.finished(guess) }
            }
        }
    }

    /// The language to decode this dictation with, or nil for auto-detect.
    /// Waits for a detection that is still running: the decode would queue
    /// behind it on the engine anyway, and its answer saves the decode the
    /// same pass.
    func finish() async -> String? {
        let following = lock.withLock { self.following }
        following?.cancel()
        await following?.value
        // Read after the last poll has ended: that poll may have started it.
        await lock.withLock { detection }?.value
        return lock.withLock { policy.pinnedLanguage }
    }
}
