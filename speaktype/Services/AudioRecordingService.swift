import AVFoundation
import Combine
import CoreMedia
import Foundation

class AudioRecordingService: NSObject, ObservableObject {
    static let shared = AudioRecordingService()  // Shared instance for settings/dashboard sync

    // Chunk publisher: emits the URL of each completed ~4-second audio chunk while recording
    let chunkPublisher = PassthroughSubject<URL, Never>()
    static let chunkDuration: TimeInterval = 4.0

    @Published var isRecording = false
    @Published var audioLevel: Float = 0.0
    @Published var audioFrequency: Float = 0.0  // Normalized 0...1 representation of pitch
    @Published var availableDevices: [AVCaptureDevice] = []
    /// The device in use: the user's preferred device when connected, otherwise
    /// a fallback. Change the preference with `selectDevice(_:)`.
    @Published private(set) var selectedDeviceId: String? {
        didSet {
            // A running recording keeps its session; startRecording() rebuilds
            // for the new device next time.
            if Self.shouldRebuildSession(
                sessionDeviceId: sessionDeviceId, selectedDeviceId: selectedDeviceId,
                isRecording: isRecording)
            {
                setupSession()
            }
        }
    }

    /// The microphone the user picked, stored under `selectedDeviceDefaultsKey`.
    /// Falling back to another device never changes it, so the preferred device
    /// is used again when it reconnects.
    private(set) var preferredDeviceId: String?

    static let selectedDeviceDefaultsKey = "selectedAudioDeviceId"

    /// The device the current capture session was built for.
    private var sessionDeviceId: String?

    private var captureSession: AVCaptureSession?
    private var audioOutput: AVCaptureAudioDataOutput?
    private var assetWriter: AVAssetWriter?
    private var assetWriterInput: AVAssetWriterInput?
    public private(set) var recordingStartTime: Date?
    private var currentFileURL: URL?
    private var isSessionStarted = false
    private var setupTask: Task<Void, Never>?
    private var isStopping = false  // Flag to prevent appending during stop

    // MARK: - Chunking state
    private var chunkAssetWriter: AVAssetWriter?
    private var chunkAssetWriterInput: AVAssetWriterInput?
    private var chunkIsSessionStarted = false
    private var chunkStartTime: Date?
    private var chunkFileURL: URL?
    private var isRotatingChunk = false  // Prevents concurrent rotations
    private var shouldDiscardCurrentRecordingOutput = false

    private let audioQueue = DispatchQueue(label: "com.speaktype.audioQueue")

    /// Validates a finished recording/chunk file: the writer (when provided) must have
    /// completed, the file must exist on disk, and AVAudioFile must be able to open it.
    /// Static and writer-optional so the file checks are unit-testable with temp files.
    static func validatedAudioFileURL(
        at url: URL,
        writer: AVAssetWriter?,
        label: String
    ) -> URL? {
        if let writer {
            switch writer.status {
            case .completed:
                break
            case .failed:
                AppLogger.error(
                    "\(label) writer failed",
                    error: writer.error,
                    category: AppLogger.audio
                )
                return nil
            case .cancelled:
                AppLogger.warning("\(label) writer was cancelled", category: AppLogger.audio)
                return nil
            default:
                AppLogger.warning(
                    "\(label) writer finished with status \(String(describing: writer.status.rawValue))",
                    category: AppLogger.audio
                )
                return nil
            }
        }

        guard FileManager.default.fileExists(atPath: url.path) else {
            AppLogger.warning("\(label) file missing after finishWriting", category: AppLogger.audio)
            return nil
        }

        do {
            _ = try AVAudioFile(forReading: url)
            return url
        } catch {
            AppLogger.error(
                "\(label) file is unreadable after finishWriting",
                error: error,
                category: AppLogger.audio
            )
            return nil
        }
    }

    private func resetMainWriterState() {
        assetWriter = nil
        assetWriterInput = nil
        currentFileURL = nil
        isSessionStarted = false
    }

    private func resetChunkWriterState() {
        chunkAssetWriter = nil
        chunkAssetWriterInput = nil
        chunkIsSessionStarted = false
        chunkStartTime = nil
        chunkFileURL = nil
        isRotatingChunk = false
    }

    override init() {
        super.init()
        // Restore the persisted device before discovery completes; AVCaptureDevice(uniqueID:)
        // resolves it directly, and fetchAvailableDevices() falls back if it is gone.
        // (didSet does not fire during init, matching the previous lazy session setup.)
        preferredDeviceId = UserDefaults.standard.string(forKey: Self.selectedDeviceDefaultsKey)
        selectedDeviceId = preferredDeviceId
        fetchAvailableDevices()
        if selectedDeviceId == nil, let first = availableDevices.first {
            selectedDeviceId = first.uniqueID
        }

        // Listen for device changes (plug/unplug)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDeviceChange),
            name: AVCaptureDevice.wasConnectedNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDeviceChange),
            name: AVCaptureDevice.wasDisconnectedNotification,
            object: nil
        )
    }

    @objc private func handleDeviceChange(_ notification: Notification) {
        print("Audio device change detected")
        if notification.name == AVCaptureDevice.wasDisconnectedNotification,
            let device = notification.object as? AVCaptureDevice
        {
            let disconnectedId = device.uniqueID
            DispatchQueue.main.async {
                self.sessionDeviceId = Self.sessionDevice(
                    self.sessionDeviceId, afterDisconnectOf: disconnectedId)
            }
        }
        fetchAvailableDevices()
    }

    /// A session's input stays bound to the device object that disconnected,
    /// even when the same microphone (same ID) is plugged back in. Forgetting
    /// the session's device makes the next rebuild check build a fresh one,
    /// without stopping a recording that is still using the old session.
    static func sessionDevice(_ sessionDeviceId: String?, afterDisconnectOf disconnectedId: String)
        -> String?
    {
        sessionDeviceId == disconnectedId ? nil : sessionDeviceId
    }

    /// Virtual devices (e.g. Microsoft Teams Audio) are hidden from selection.
    static func isSelectableDevice(named name: String) -> Bool {
        !name.localizedCaseInsensitiveContains("Microsoft Teams")
    }

    /// Pure selection policy: keep the persisted device while it is still connected,
    /// otherwise fall back to the first selectable device; nil when none remain.
    static func resolveSelection(devices: [AudioDevice], persistedId: String?) -> String? {
        let selectable = devices.filter { isSelectableDevice(named: $0.name) }
        if let persistedId, selectable.contains(where: { $0.id == persistedId }) {
            return persistedId
        }
        return selectable.first?.id
    }

    func fetchAvailableDevices() {
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone],
            mediaType: .audio,
            position: .unspecified
        )
        DispatchQueue.main.async {
            self.availableDevices = discoverySession.devices.filter { device in
                Self.isSelectableDevice(named: device.localizedName)
            }
            self.applyDeviceList(self.availableDevices.map {
                AudioDevice(id: $0.uniqueID, name: $0.localizedName)
            })
        }
    }

    /// Updates the device in use for the connected `devices`: the preferred
    /// device when connected, otherwise the first one. The preference itself is
    /// untouched. Only assigns on an actual change so didSet does not fire
    /// redundantly; with no devices left the selection stays as it was.
    func applyDeviceList(_ devices: [AudioDevice]) {
        let resolved = Self.resolveSelection(devices: devices, persistedId: preferredDeviceId)
        if let resolved, resolved != selectedDeviceId {
            selectedDeviceId = resolved
        }
    }

    /// The user picked `deviceId` in Settings → Audio: store it as the
    /// preference and use it.
    func selectDevice(_ deviceId: String) {
        preferredDeviceId = deviceId
        UserDefaults.standard.set(deviceId, forKey: Self.selectedDeviceDefaultsKey)
        selectedDeviceId = deviceId
    }

    /// Rebuilding stops the running capture session, so it must never happen
    /// while a recording is using it.
    static func shouldRebuildSession(
        sessionDeviceId: String?, selectedDeviceId: String?, isRecording: Bool
    ) -> Bool {
        !isRecording && sessionDeviceId != selectedDeviceId
    }

    func setupSession() {
        captureSession?.stopRunning()
        captureSession = AVCaptureSession()
        sessionDeviceId = nil

        guard let deviceId = selectedDeviceId,
            let device = AVCaptureDevice(uniqueID: deviceId),
            let input = try? AVCaptureDeviceInput(device: device)
        else {
            print("Failed to find or add device with ID: \(selectedDeviceId ?? "nil")")
            return
        }

        if captureSession?.canAddInput(input) == true {
            captureSession?.addInput(input)
            sessionDeviceId = deviceId
        }

        audioOutput = AVCaptureAudioDataOutput()
        if captureSession?.canAddOutput(audioOutput!) == true {
            captureSession?.addOutput(audioOutput!)
            audioOutput?.setSampleBufferDelegate(self, queue: audioQueue)
        }

        // Don't start session here - only start when recording begins
        // This prevents continuous CPU usage when idle
    }

    /// Pre-warm the capture session so first recording starts instantly
    func prewarmSession() {
        if captureSession == nil { setupSession() }

        audioQueue.async {
            guard let session = self.captureSession, !session.isRunning else { return }
            print("🎤 Pre-warming audio capture session...")
            session.startRunning()
            // Give it a moment to fully initialize
            Thread.sleep(forTimeInterval: 0.3)
            print("🎤 Audio capture session ready")
        }
    }

    func startRecording() {
        requestPermission()

        guard !isRecording else { return }
        if captureSession == nil
            || Self.shouldRebuildSession(
                sessionDeviceId: sessionDeviceId, selectedDeviceId: selectedDeviceId,
                isRecording: false)
        {
            setupSession()
        }

        // 1. Reset flags and stale writer state before any new samples arrive.
        isStopping = false
        shouldDiscardCurrentRecordingOutput = false
        resetMainWriterState()
        resetChunkWriterState()
        isRecording = true

        // 2. Wrap setup in a Task so stopRecording can wait for it
        setupTask = Task { @MainActor in
            // Ensure capture session is running before setting up the writer
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                audioQueue.async {
                    if self.captureSession?.isRunning != true {
                        print("🎤 Starting capture session...")
                        self.captureSession?.startRunning()
                        // Wait for session to be ready
                        Thread.sleep(forTimeInterval: 0.3)
                        print("🎤 Capture session started")
                    }
                    continuation.resume()
                }
            }

            let url = getRecordingsDirectory().appendingPathComponent(
                "recording-\(Date().timeIntervalSince1970).wav")
            currentFileURL = url

            do {
                assetWriter = try AVAssetWriter(outputURL: url, fileType: .wav)

                // Use standard WAV format compatible with WhisperKit
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVSampleRateKey: 16000.0,
                    AVNumberOfChannelsKey: 1,
                    AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false,
                    AVLinearPCMIsBigEndianKey: false,
                    AVLinearPCMIsNonInterleaved: false,
                ]

                assetWriterInput = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
                assetWriterInput?.expectsMediaDataInRealTime = true

                if assetWriter?.canAdd(assetWriterInput!) == true {
                    assetWriter?.add(assetWriterInput!)
                }

                assetWriter?.startWriting()
                isSessionStarted = false

                DispatchQueue.main.async {
                    self.audioLevel = 0.0
                    self.audioFrequency = 0.0
                }

                print("Recording started: \(url.lastPathComponent)")

            } catch {
                print("Error starting recording: \(error)")
                isRecording = false  // Revert if failed
                audioQueue.async {
                    self.captureSession?.stopRunning()
                }
            }
        }
    }

    func stopRecording(discardOutput: Bool = false) async -> URL? {
        // Wait for setup to complete if it's running
        _ = await setupTask?.value

        guard isRecording, let url = currentFileURL else { return nil }
        shouldDiscardCurrentRecordingOutput = discardOutput

        // Ensure minimum recording duration to prevent empty/corrupted WAV files
        if let startTime = currentFileURL?.path.components(separatedBy: "-").last?
            .replacingOccurrences(of: ".wav", with: ""),
            let startTimestamp = Double(startTime)
        {
            let duration = Date().timeIntervalSince1970 - startTimestamp
            if duration < 0.5 {
                try? await Task.sleep(nanoseconds: UInt64((0.5 - duration) * 1_000_000_000))
            }
        }

        // Set stopping flag BEFORE anything else to prevent race conditions
        isStopping = true
        isRecording = false  // Stop capturing new frames immediately
        DispatchQueue.main.async {
            self.audioLevel = 0.0
            self.audioFrequency = 0.0
        }

        return await withCheckedContinuation { continuation in
            audioQueue.async {
                // --- Finalize the last in-flight chunk ---
                let finishGroup = DispatchGroup()
                var finalizedRecordingURL: URL?
                let discardOutput = self.shouldDiscardCurrentRecordingOutput

                if let lastChunkInput = self.chunkAssetWriterInput,
                    let lastChunkWriter = self.chunkAssetWriter,
                    let lastChunkURL = self.chunkFileURL,
                    self.chunkIsSessionStarted
                {
                    self.resetChunkWriterState()

                    finishGroup.enter()
                    lastChunkInput.markAsFinished()
                    lastChunkWriter.finishWriting {
                        self.audioQueue.async {
                            if discardOutput {
                                try? FileManager.default.removeItem(at: lastChunkURL)
                            } else if let validChunkURL = Self.validatedAudioFileURL(
                                at: lastChunkURL,
                                writer: lastChunkWriter,
                                label: "Final chunk"
                            ) {
                                print("🔪 Final chunk saved: \(validChunkURL.lastPathComponent)")
                                self.chunkPublisher.send(validChunkURL)
                            } else {
                                try? FileManager.default.removeItem(at: lastChunkURL)
                            }
                            finishGroup.leave()
                        }
                    }
                }

                // --- Finalize main (full) recording ---
                let writer = self.assetWriter
                let writerInput = self.assetWriterInput
                self.resetMainWriterState()

                if let writer {
                    finishGroup.enter()
                    writerInput?.markAsFinished()
                    writer.finishWriting {
                        self.audioQueue.async {
                            if discardOutput {
                                try? FileManager.default.removeItem(at: url)
                            } else {
                                finalizedRecordingURL = Self.validatedAudioFileURL(
                                    at: url,
                                    writer: writer,
                                    label: "Recording"
                                )
                                if let finalizedRecordingURL {
                                    print("Recording finished saving to \(finalizedRecordingURL.path)")
                                } else {
                                    try? FileManager.default.removeItem(at: url)
                                }
                            }
                            finishGroup.leave()
                        }
                    }
                }

                finishGroup.notify(queue: self.audioQueue) {
                    // Keep microphone fully idle outside active recordings.
                    self.captureSession?.stopRunning()
                    self.isStopping = false
                    self.shouldDiscardCurrentRecordingOutput = false
                    continuation.resume(returning: finalizedRecordingURL)
                }
            }
        }
    }

    func requestPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: break
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        default:
            print("Microphone access denied")
        }
    }

    private func getRecordingsDirectory() -> URL {
        // Use Application Support instead of Documents for app-managed storage
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]

        let recordingsDir =
            appSupport
            .appendingPathComponent("SpeakType")
            .appendingPathComponent("Recordings")

        // Create directory if it doesn't exist
        try? FileManager.default.createDirectory(
            at: recordingsDir,
            withIntermediateDirectories: true
        )

        return recordingsDir
    }

    private func getChunksDirectory() -> URL {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]

        let chunksDir =
            appSupport
            .appendingPathComponent("SpeakType")
            .appendingPathComponent("Chunks")

        try? FileManager.default.createDirectory(
            at: chunksDir,
            withIntermediateDirectories: true
        )

        return chunksDir
    }
}

extension AudioRecordingService: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // Only process audio when actually recording (saves CPU)
        guard isRecording else { return }

        processAudioLevel(from: sampleBuffer)

        // Don't append if we're stopping - prevents race condition crash
        guard !isStopping else { return }
        guard let writer = assetWriter, let input = assetWriterInput else { return }

        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        // --- Main writer (full recording) ---
        if writer.status == .writing {
            if !isSessionStarted {
                writer.startSession(atSourceTime: pts)
                isSessionStarted = true
            }

            if input.isReadyForMoreMediaData {
                guard !isStopping else { return }
                input.append(sampleBuffer)
            }
        }

        // --- Chunk writer (background segments) ---
        appendToChunk(sampleBuffer: sampleBuffer, pts: pts)
    }

    // MARK: - Chunk Writer Helpers (audioQueue)

    private func appendToChunk(sampleBuffer: CMSampleBuffer, pts: CMTime) {
        guard !isStopping else { return }

        // Initialize first chunk on first buffer
        if chunkAssetWriter == nil {
            startNewChunkWriter(startingAt: pts)
        }

        guard let cw = chunkAssetWriter, let ci = chunkAssetWriterInput,
            cw.status == .writing
        else { return }

        if !chunkIsSessionStarted {
            cw.startSession(atSourceTime: pts)
            chunkIsSessionStarted = true
            chunkStartTime = Date()
        }

        if ci.isReadyForMoreMediaData {
            guard !isStopping else { return }
            ci.append(sampleBuffer)
        }

        // Rotate chunk after chunkDuration seconds
        guard
            Self.shouldRotateChunk(
                chunkStartTime: chunkStartTime,
                now: Date(),
                isRotatingChunk: isRotatingChunk
            )
        else { return }

        rotateChunk(nextStartPTS: pts)
    }

    /// Pure rotation decision: rotate once the in-flight chunk has been open for
    /// `chunkDuration` or longer. A nil `chunkStartTime` means no chunk session has
    /// started yet (the writer is created lazily on the first buffer), so there is
    /// nothing to rotate. `isRotatingChunk` is the re-entrancy guard.
    static func shouldRotateChunk(
        chunkStartTime: Date?,
        now: Date,
        isRotatingChunk: Bool,
        chunkDuration: TimeInterval = AudioRecordingService.chunkDuration
    ) -> Bool {
        guard !isRotatingChunk, let start = chunkStartTime else { return false }
        return now.timeIntervalSince(start) >= chunkDuration
    }

    private func startNewChunkWriter(startingAt pts: CMTime) {
        let url = getChunksDirectory().appendingPathComponent(
            "chunk-\(Date().timeIntervalSince1970).wav")
        chunkFileURL = url

        guard let cw = try? AVAssetWriter(outputURL: url, fileType: .wav) else { return }

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        let ci = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
        ci.expectsMediaDataInRealTime = true

        if cw.canAdd(ci) { cw.add(ci) }
        cw.startWriting()

        chunkAssetWriter = cw
        chunkAssetWriterInput = ci
        chunkIsSessionStarted = false
    }

    private func rotateChunk(nextStartPTS: CMTime) {
        isRotatingChunk = true

        guard let oldWriter = chunkAssetWriter,
            let oldInput = chunkAssetWriterInput,
            let finishedURL = chunkFileURL
        else {
            isRotatingChunk = false
            return
        }

        // Detach before finishing so new samples go to the fresh writer
        chunkAssetWriter = nil
        chunkAssetWriterInput = nil
        chunkIsSessionStarted = false
        chunkStartTime = nil
        chunkFileURL = nil

        // Spin up the next chunk immediately so no audio is lost
        startNewChunkWriter(startingAt: nextStartPTS)
        isRotatingChunk = false

        // Finish the old writer asynchronously
        oldInput.markAsFinished()
        oldWriter.finishWriting { [weak self] in
            guard let self = self else { return }
            if self.shouldDiscardCurrentRecordingOutput {
                try? FileManager.default.removeItem(at: finishedURL)
            } else {
                print("🔪 Chunk saved: \(finishedURL.lastPathComponent)")
                self.chunkPublisher.send(finishedURL)
            }
        }
    }

    private func processAudioLevel(from sampleBuffer: CMSampleBuffer) {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
            let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)?.pointee
        else { return }

        var audioBufferList = AudioBufferList()
        var blockBuffer: CMBlockBuffer?

        CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: &audioBufferList,
            bufferListSize: MemoryLayout<AudioBufferList>.size,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: &blockBuffer
        )

        guard let data = audioBufferList.mBuffers.mData else { return }

        // Safety check for bytes per frame
        let bytesPerFrame = Int(asbd.mBytesPerFrame)
        guard bytesPerFrame > 0 else { return }

        let frameCount = Int(audioBufferList.mBuffers.mDataByteSize) / bytesPerFrame

        let samples: SampleData
        if (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0 {
            // Float32 Processing (Standard on Mac)
            let actualData = data.assumingMemoryBound(to: Float.self)
            samples = .float32(Array(UnsafeBufferPointer(start: actualData, count: frameCount)))
        } else if asbd.mBitsPerChannel == 16 {
            // Int16 Processing (Fallback)
            let actualData = data.assumingMemoryBound(to: Int16.self)
            samples = .int16(Array(UnsafeBufferPointer(start: actualData, count: frameCount)))
        } else if asbd.mBitsPerChannel == 32 {
            // Int32 Processing
            let actualData = data.assumingMemoryBound(to: Int32.self)
            samples = .int32(Array(UnsafeBufferPointer(start: actualData, count: frameCount)))
        } else {
            samples = .unsupported(frameCount: frameCount)
        }

        guard let metrics = Self.audioMetrics(samples: samples, sampleRate: asbd.mSampleRate)
        else { return }

        DispatchQueue.main.async {
            self.audioLevel = metrics.level
            self.audioFrequency = metrics.frequency
        }
    }
}

// MARK: - Pure DSP

extension AudioRecordingService {
    /// Raw audio samples lifted out of a CMSampleBuffer, one case per PCM layout the
    /// capture pipeline handles. `.unsupported` carries only the frame count so unknown
    /// formats (e.g. 24-bit int) keep the original behavior: zero metrics published.
    enum SampleData {
        case float32([Float])
        case int16([Int16])
        case int32([Int32])
        case unsupported(frameCount: Int)
    }

    /// Pure level/pitch math behind `processAudioLevel(from:)`: stride-4 subsampling,
    /// RMS → dB (0.0001 floor), -50…0 dB clamp + linear normalize, a <0.01 signal gate
    /// that also zeroes zero-crossings, and ZCR × 5.0 clamped to 0…1 as a pitch proxy.
    /// Returns nil when there are fewer samples than one stride step (no UI update).
    static func audioMetrics(
        samples: SampleData,
        sampleRate: Double
    ) -> (level: Float, frequency: Float)? {
        let stride = 4
        let frameCount: Int
        switch samples {
        case .float32(let data): frameCount = data.count
        case .int16(let data): frameCount = data.count
        case .int32(let data): frameCount = data.count
        case .unsupported(let count): frameCount = count
        }
        let samplesToRead = frameCount / stride

        guard samplesToRead > 0 else { return nil }

        var sumSquares: Float = 0.0
        var zeroCrossings: Int = 0
        var previousSample: Float = 0.0

        switch samples {
        case .float32(let actualData):
            previousSample = actualData[0]

            for i in 0..<samplesToRead {
                let sample = actualData[i * stride]
                sumSquares += sample * sample

                // Zero Crossing Check
                if (previousSample > 0 && sample <= 0) || (previousSample <= 0 && sample > 0) {
                    zeroCrossings += 1
                }
                previousSample = sample
            }
        case .int16(let actualData):
            previousSample = Float(actualData[0])

            for i in 0..<samplesToRead {
                let sample = Float(actualData[i * stride]) / 32768.0
                sumSquares += sample * sample

                if (previousSample > 0 && sample <= 0) || (previousSample <= 0 && sample > 0) {
                    zeroCrossings += 1
                }
                previousSample = sample
            }
        case .int32(let actualData):
            previousSample = Float(actualData[0])

            for i in 0..<samplesToRead {
                let sample = Float(actualData[i * stride]) / 2147483648.0
                sumSquares += sample * sample

                if (previousSample > 0 && sample <= 0) || (previousSample <= 0 && sample > 0) {
                    zeroCrossings += 1
                }
                previousSample = sample
            }
        case .unsupported:
            // No samples are read; the math below yields (0, 0), matching the
            // original code's fallthrough for unrecognized formats.
            break
        }

        let rms = sqrt(sumSquares / Float(samplesToRead))

        // Convert to Decibels
        // 20 * log10(rms) gives dB.
        let dB = 20 * log10(rms > 0 ? rms : 0.0001)

        // Normalize to 0...1 for UI
        // Tuned to -50.0 dB for smoother response (less jittery than -60)
        let lowerLimit: Float = -50.0
        let upperLimit: Float = 0.0

        // Clamp
        let clamped = max(lowerLimit, min(upperLimit, dB))

        // Linear mapping
        var normalizedLevel = (clamped - lowerLimit) / (upperLimit - lowerLimit)

        // Signal Gate: Minimal gate to avoid absolute zero, but allow quiet sounds
        if normalizedLevel < 0.01 {
            normalizedLevel = 0
            zeroCrossings = 0
        }

        // Calculate approximate frequency from ZCR
        // Frequency = (Zero Crossings * Sample Rate) / (2 * N)
        // Note: 'stride' reduces effective sample rate for this calculation, so we adjust
        let effectiveSampleRate = Float(sampleRate) / Float(stride)
        let _ = (Float(zeroCrossings) * effectiveSampleRate) / (2.0 * Float(samplesToRead))

        // Normalize Frequency for UI (0...1)
        // Human voice fundamental freq is roughly 85Hz - 255Hz, harmonics go higher.
        // Let's map 0-3000Hz (speech range) to 0-1 for visualization
        // But ZCR is noisy, so we just want "more zcr" = "higher pitch"
        // Let's just normalize ZCR relative to the number of samples
        let zcr = Float(zeroCrossings) / Float(samplesToRead)

        // Empirically, ZCR for speech varies. Let's amplify likely speech range.
        var normalizedFreq = zcr * 5.0  // Gain to make changes visible
        normalizedFreq = max(0.0, min(1.0, normalizedFreq))

        return (level: normalizedLevel, frequency: normalizedFreq)
    }
}
