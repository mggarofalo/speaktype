import AVFoundation
import Combine
import CoreMedia
import SwiftUI

struct MiniRecorderView: View {
    @ObservedObject private var audioRecorder = AudioRecordingService.shared
    private var whisperService: WhisperService { WhisperService.shared }
    @State private var isListening = false

    @State private var isProcessing = false
    @State private var statusMessage = "Transcribing..."
    @State private var isWarmingUp = false
    @State private var showAccessibilityWarning = false
    var onCommit: ((String) -> Void)?
    var onCancel: (() -> Void)?

    @AppStorage("selectedModelVariant") private var selectedModel: String = ""
    @AppStorage("recordingMode") private var recordingMode: Int = 0
    @AppStorage("transcriptionLanguage") private var transcriptionLanguage: String = "auto"
    @AppStorage("recentTranscriptionLanguages") private var recentLanguagesString: String = ""
    private let quickLanguageDefaults = ["en", "es", "fr", "de", "hi", "pt", "ja", "zh"]

    private var recentLanguageCodes: [String] {
        recentLanguagesString.split(separator: ",").map(String.init).filter { !$0.isEmpty }
    }

    private var quickLanguageCodes: [String] {
        var orderedCodes: [String] = []
        let candidateCodes = [modelLanguage] + recentLanguageCodes + quickLanguageDefaults

        for code in candidateCodes where code != "auto" {
            guard !orderedCodes.contains(code) else { continue }
            guard GeneralSettingsTab.whisperLanguages.contains(where: { $0.code == code }) else {
                continue
            }
            orderedCodes.append(code)
        }

        return Array(orderedCodes.prefix(6))
    }

    private func updateRecentLanguages(code: String) {
        guard code != "auto" else { return }
        var recents = recentLanguageCodes.filter { $0 != code }
        recents.insert(code, at: 0)
        recentLanguagesString = recents.prefix(5).joined(separator: ",")
    }

    private func setLanguage(_ code: String) {
        LanguagePreferences.setLanguage(code, forModel: selectedModel)
        updateRecentLanguages(code: code)
    }

    /// The selection for the current model. Touches `transcriptionLanguage` so
    /// the view re-renders on change — `setLanguage` always mirrors to it.
    private var modelLanguage: String {
        _ = transcriptionLanguage
        return LanguagePreferences.storedLanguage(forModel: selectedModel)
    }

    private var isEnglishOnlyModel: Bool {
        LanguagePreferences.isEnglishOnly(selectedModel)
    }

    private var currentLanguageLabel: String {
        if isEnglishOnlyModel { return "English" }
        if modelLanguage == "auto" { return "Auto" }
        return spokenLanguageDisplayName(for: modelLanguage)
    }

    private var spokenLanguageHelpText: String {
        if isEnglishOnlyModel {
            return
                "This model is English-only, so it always transcribes English. Choose a multilingual model to dictate in another language."
        }

        if modelLanguage == "auto" {
            return "Spoken language hint: Auto-detect. SpeakType will try to detect the language you are speaking."
        }

        return
            "Spoken language hint: \(spokenLanguageDisplayName(for: modelLanguage)). If this does not match the language you actually speak, the result may be inaccurate or come back in the wrong language."
    }

    /// What auto-detect actually settled on, shown only when it could differ
    /// from what the user asked for.
    private var detectedLanguageLabel: String? {
        guard !isEnglishOnlyModel, modelLanguage == "auto",
            let code = whisperService.lastDetectedLanguage
        else { return nil }
        return spokenLanguageDisplayName(for: code)
    }

    private var isAccessibilityEnabled: Bool {
        AXIsProcessTrusted()
    }

    // MARK: - State for Escape key cancellation
    @State private var cancelCommit = false

    /// Identifies the spoken language during an "Auto-detect" dictation, so
    /// the decode at key-up does not have to. Nil when it does not apply.
    @State private var languageDetector: LiveLanguageDetector?
    @State private var globalEscapeMonitor: Any?
    @State private var localEscapeMonitor: Any?

    // MARK: - Live waveform
    // A rolling window of the most recent real audio levels. Sampled on a fixed
    // cadence (independent of the audio callback rate) so the bars scroll at a
    // steady speed, newest on the right — a live readout of the actual signal.
    private static let waveformBarCount = 15
    @State private var waveformSamples: [CGFloat] = Array(
        repeating: 0, count: waveformBarCount)
    private let waveformTimer = Timer.publish(every: 0.06, on: .main, in: .common)
        .autoconnect()

    // Map a normalized 0...1 audio level to a bar height. sqrt gives quiet speech
    // a visible lift without letting loud peaks run past the max.
    private func barHeight(for level: CGFloat) -> CGFloat {
        let baseHeight: CGFloat = 4
        let maxHeight: CGFloat = 28
        let amplitude = min(max(sqrt(level), 0), 1)
        return baseHeight + (maxHeight - baseHeight) * amplitude
    }

    // Default Init for Preview
    init(onCommit: ((String) -> Void)? = nil, onCancel: (() -> Void)? = nil) {
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        ZStack {
            backgroundView

            if isWarmingUp || whisperService.isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .colorScheme(.dark)
                    Text("Warming up model...")
                        .font(Typography.labelMedium)
                        .foregroundColor(.white.opacity(0.9))
                }
                .transition(.opacity)
            } else if isProcessing {
                VStack(spacing: 2) {
                    Text(statusMessage)
                        .font(Typography.labelMedium)
                        .foregroundColor(.white)
                    // Auto-detect is otherwise invisible: a wrong guess just
                    // looks like a bad transcript, so name what it picked.
                    if let detectedLanguageLabel {
                        Text("Detected: \(detectedLanguageLabel)")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 12) {
                    stopButton

                    // Waveform - bar visualizer style
                    HStack(spacing: 3) {
                        ForEach(0..<Self.waveformBarCount, id: \.self) { index in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.white.opacity(0.7))
                                .frame(width: 3, height: barHeight(for: waveformSamples[index]))
                                .animation(
                                    .easeInOut(duration: 0.12), value: waveformSamples[index])
                        }
                    }
                    .frame(height: 30)

                    HStack(spacing: 8) {
                        Menu {
                            Button("Auto-detect") { setLanguage("auto") }

                            if !quickLanguageCodes.isEmpty {
                                Divider()
                                ForEach(quickLanguageCodes, id: \.self) { code in
                                    if let lang = GeneralSettingsTab.whisperLanguages.first(where: {
                                        $0.code == code
                                    }) {
                                        Button(lang.name) { setLanguage(code) }
                                    }
                                }
                            }

                            Divider()
                            Menu("More languages") {
                                ForEach(GeneralSettingsTab.whisperLanguages, id: \.code) { lang in
                                    Button(lang.name) { setLanguage(lang.code) }
                                }
                            }

                            if !recentLanguageCodes.isEmpty {
                                Divider()
                                Button("Clear recents") { recentLanguagesString = "" }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(currentLanguageLabel)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.92))
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                if !isEnglishOnlyModel {
                                    DoubleChevronIcon(color: .white.opacity(0.92))
                                }
                            }
                            .frame(maxWidth: 74, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(isEnglishOnlyModel ? 0.08 : 0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        .menuIndicator(.hidden)
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        // Inert on a .en model — whisper.cpp emits English from
                        // those whatever is requested.
                        .disabled(isEnglishOnlyModel)
                        .help(spokenLanguageHelpText)

                        // Recording mode indicator
                        Image(systemName: recordingMode == 0 ? "hand.tap.fill" : "repeat.1")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .help(recordingMode == 0 ? "Hold to Record" : "Toggle to Record")
                    }
                }
                .padding(.horizontal, 12)
                .transition(.opacity)
            }
        }
        .frame(width: 260, height: 50)
        .clipShape(RoundedRectangle(cornerRadius: 25))
        .shadow(color: .black.opacity(0.25), radius: 8, x: 0, y: 2)
        .contextMenu {
            modelSelectionMenu
        }
        .onReceive(NotificationCenter.default.publisher(for: .recordingStartRequested)) { _ in
            startRecording()
        }
        .onReceive(NotificationCenter.default.publisher(for: .finishRecordingForTermination)) { _ in
            cancelCommit = true
            if isListening || audioRecorder.isRecording { stopAndTranscribe() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .recordingStopRequested)) { _ in
            stopAndTranscribe()
        }
        .onReceive(NotificationCenter.default.publisher(for: .recordingCancelRequested)) { _ in
            cancelRecording()
        }
        .onAppear {
            initializedService()

            // Set up Escape key monitors
            globalEscapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == 53 {
                    Task { @MainActor in self.handleEscape() }
                }
            }
            localEscapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                // Consume Escape only when it acts on a dictation; otherwise
                // History search, popovers and sheets need it.
                guard event.keyCode == 53, self.isEscapeActionable else { return event }
                Task { @MainActor in self.handleEscape() }
                return nil
            }
        }
        .onDisappear {
            if let globalEscapeMonitor = globalEscapeMonitor {
                NSEvent.removeMonitor(globalEscapeMonitor)
            }
            if let localEscapeMonitor = localEscapeMonitor {
                NSEvent.removeMonitor(localEscapeMonitor)
            }
        }
        .onChange(of: isListening) {
            // Clear the trace when a session ends so the next one starts flat.
            if !isListening {
                waveformSamples = Array(repeating: 0, count: Self.waveformBarCount)
            }
        }
        .onReceive(waveformTimer) { _ in
            // Push the latest real level onto the rolling window while recording.
            guard isListening else { return }
            waveformSamples.removeFirst()
            waveformSamples.append(CGFloat(audioRecorder.audioLevel))
        }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            // Ensure focus if needed
        }
        .background(
            KeyEventHandlerView(onEscape: {
                handleEscape()
            })
        )
        .alert("Accessibility Permission Required", isPresented: $showAccessibilityWarning) {
            Button("Open Settings") {
                if let url = URL(
                    string:
                        "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
                ) {
                    NSWorkspace.shared.open(url)
                }
            }
            Button("Continue Anyway", role: .cancel) {}
        } message: {
            Text(
                "Accessibility is disabled. Transcribed text will be copied to clipboard but won't auto-paste into apps.\n\nEnable it in System Settings → Privacy & Security → Accessibility."
            )
        }
    }

    // MARK: - Subviews

    private var stopButton: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)  // Squircle
                .fill(Color(red: 1.0, green: 0.2, blue: 0.2))  // Bright Red
                .frame(width: 32, height: 32)  // Smaller button
                .shadow(color: Color.red.opacity(0.4), radius: 4, x: 0, y: 0)

            // Inner square icon
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.black.opacity(0.4))
                .frame(width: 10, height: 10)
        }
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture {
            handleHotkeyTrigger()
        }
    }

    private var backgroundView: some View {
        ZStack {
            // Dark background with blur, all clipped to capsule
            VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow, cornerRadius: 25)
                .clipShape(RoundedRectangle(cornerRadius: 25))

            RoundedRectangle(cornerRadius: 25)
                .fill(Color.black.opacity(0.85))

            // Subtle border
            RoundedRectangle(cornerRadius: 25)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var modelSelectionMenu: some View {
        ForEach(AIModel.availableModels) { model in
            Button {
                let previousModel = selectedModel
                selectedModel = model.variant

                // Pre-load the new model immediately so the first transcription isn't slow
                if model.variant != previousModel {
                    Task {
                        await MainActor.run { isWarmingUp = true }
                        do {
                            try await whisperService.loadModel(variant: model.variant)
                            debugLog("Model pre-loaded after switch: \(model.variant)")
                        } catch {
                            debugLog("Model pre-load failed: \(error.localizedDescription)")
                        }
                        await MainActor.run { isWarmingUp = false }
                    }
                }
            } label: {
                if selectedModel == model.variant {
                    Label(model.name, systemImage: "checkmark")
                } else {
                    Text(model.name)
                }
            }
        }
    }

    // MARK: - Logic

    private func initializedService() {
        // Pre-warm the audio capture session for instant first recording
        audioRecorder.prewarmSession()

        ModelPreload.start(service: whisperService) { debugLog($0) }
    }

    /// The recording has ended, however it ended: resume whatever media the
    /// app paused for it.
    private func endListening() {
        isListening = false
        MediaPlaybackService.shared.resumeAfterRecording()
    }

    private func handleHotkeyTrigger() {
        if isListening {
            stopAndTranscribe()
        } else {
            startRecording()
        }
    }

    private func cancelRecording() {
        cancelCommit = true
        guard !isProcessing, !TranscriptionLifecycle.shared.isTerminating else { return }

        guard isListening || audioRecorder.isRecording else {
            isProcessing = false
            onCancel?()
            return
        }

        // Claim capture synchronously so a quit/stop notification cannot start
        // a second finalizer while cancellation awaits the writer.
        endListening()
        isProcessing = true
        languageDetector = nil
        TranscriptionLifecycle.shared.perform {
            _ = await audioRecorder.stopRecording(discardOutput: true)

            await MainActor.run {
                isListening = false
                isProcessing = false
                statusMessage = "Transcribing..."
                onCancel?()
            }
        }
    }

    private func startRecording() {
        guard !TranscriptionLifecycle.shared.isTerminating else { return }
        guard !isProcessing else {
            debugLog("Already processing, ignoring start request")
            return
        }

        guard !isListening else {
            debugLog("Already listening, ignoring duplicate start request")
            return
        }

        // Check if accessibility is enabled - warn but don't block
        if !isAccessibilityEnabled {
            showAccessibilityWarning = true
        }

        // Check if model is selected BEFORE starting recording
        guard !selectedModel.isEmpty else {
            debugLog("No model selected - showing error")
            isProcessing = true
            statusMessage = "No model selected"

            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                isProcessing = false
                onCancel?()
            }
            return
        }

        // The CoreML catalog is loaded lazily and scanned off the main actor.
        // During the brief startup window, avoid misreporting an installed model
        // as missing. A hold-to-record gesture may already have ended by the time
        // the scan finishes, so ask for a fresh hotkey press instead of starting
        // a recording after the user's release.
        let modelManager = ModelManager.shared
        guard modelManager.isActiveInventoryReady else {
            debugLog("Model inventory still loading")
            isProcessing = true
            statusMessage = "Checking downloaded models…"

            Task { @MainActor in
                await modelManager.ensureActiveInventoryReady()
                statusMessage = "Ready — press the hotkey again"
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                isProcessing = false
                onCancel?()
            }
            return
        }

        // Check if model is downloaded (engine-aware — the whisper.cpp models
        // live in their own store and are invisible to ModelDownloadService).
        guard ModelManager.shared.isDownloaded(variant: selectedModel) else {
            debugLog("Model not downloaded - showing error")
            isProcessing = true
            statusMessage = "Model not downloaded"

            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                isProcessing = false
                onCancel?()
            }
            return
        }

        cancelCommit = false

        debugLog("Starting recording...")
        audioRecorder.startRecording()
        startLanguageDetection()
        isListening = true
        // Pause only once a recording really starts (opt-in, #63).
        MediaPlaybackService.shared.pauseForRecording()
    }

    /// Only whisper.cpp dictations on "Auto-detect" detect while recording;
    /// everything else already knows its language or decodes as before.
    private func startLanguageDetection() {
        languageDetector = nil
        guard whisperService.acceptsCapturedSamples,
            LanguagePreferences.effectiveLanguage(forModel: selectedModel)
                == LanguagePreferences.autoCode,
            let capture = audioRecorder.currentCapture
        else { return }

        let whisperService = whisperService
        let detector = LiveLanguageDetector { samples in
            await whisperService.detectLanguage(samples: samples)
        }
        detector.follow { capture.samples(from: $0) }
        languageDetector = detector
    }

    /// The language to decode a captured dictation with. The setting is read
    /// at stop, so a language picked in the panel while recording wins over
    /// whatever was detected.
    private func languageForCapturedDictation(_ detector: LiveLanguageDetector?) async
        -> String
    {
        let language = LanguagePreferences.effectiveLanguage(forModel: selectedModel)
        guard language == LanguagePreferences.autoCode else { return language }
        return await detector?.finish() ?? language
    }

    private func stopAndTranscribe() {
        debugLog("stopAndTranscribe called")

        guard !isProcessing, isListening || audioRecorder.isRecording else {
            debugLog("Not listening, ignoring duplicate stop request")
            return
        }

        // Check if model is selected
        guard !selectedModel.isEmpty else {
            debugLog("No model selected - cannot transcribe")
            Task { @MainActor in
                endListening()
                isProcessing = false
                statusMessage = "No AI model selected. Go to Settings → AI Models to download one."

                // Show error for 3 seconds
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                onCancel?()
            }
            return
        }

        endListening()
        isProcessing = true
        TranscriptionLifecycle.shared.perform {
            let recording = await stopCapture()
            debugLog("Recording stopped: \(recording == nil ? "nothing captured" : "ok")")

            guard let recording else {
                debugLog("No recording, cancelling")
                await MainActor.run {
                    languageDetector = nil
                    isListening = false
                    isProcessing = false
                    onCancel?()
                }
                return
            }

            await MainActor.run {
                isListening = false
                isProcessing = true
                statusMessage = "Transcribing..."
            }

            // Always transcribe the full recording in one pass: stitching
            // separately decoded segments repeated phrases at the boundaries.
            await processRecording(recording)
        }
    }

    /// A stopped recording: in-memory audio when the engine can take it (so
    /// nothing waits on the file), otherwise the finalised WAV.
    private enum StoppedRecording {
        case captured(AudioRecordingService.CapturedRecording)
        case file(URL)
    }

    private func stopCapture() async -> StoppedRecording? {
        if whisperService.acceptsCapturedSamples {
            return await audioRecorder.stopRecordingCapturingSamples().map { .captured($0) }
        }
        return await audioRecorder.stopRecording().map { .file($0) }
    }

    /// Escape acts on a dictation only while it records, transcribes or loads
    /// its model. Outside those states Escape belongs to whatever window has it.
    /// A model load started elsewhere (Settings, History) is not a dictation:
    /// a dictation's own load runs under `isProcessing` or `isWarmingUp`.
    static func isEscapeActionable(
        isListening: Bool, isProcessing: Bool, isWarmingUp: Bool
    ) -> Bool {
        isListening || isProcessing || isWarmingUp
    }

    private var isEscapeActionable: Bool {
        Self.isEscapeActionable(
            isListening: isListening, isProcessing: isProcessing, isWarmingUp: isWarmingUp)
    }

    private func handleEscape() {
        guard isEscapeActionable else { return }

        debugLog("Escape pressed - cancelling immediate commit")
        cancelCommit = true

        if isListening {
            endListening()
            isProcessing = true
            TranscriptionLifecycle.shared.perform {
                let recording = await stopCapture()

                await MainActor.run {
                    isListening = false
                    isProcessing = true
                    statusMessage = "Stopping transcription..."
                }

                if let recording {
                    // Let it process in the background and save to history, but don't commit to UI
                    await processRecording(recording)
                } else {
                    // No usable recording: end the dictation so the next one can
                    // start and Escape stops being consumed.
                    await MainActor.run {
                        languageDetector = nil
                        isProcessing = false
                        onCancel?()
                    }
                }
            }
        } else {
            // Already processing, just show stopping and quickly dismiss
            statusMessage = "Stopping transcription..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                onCancel?()
            }
        }
    }

    private func debugLog(_ message: String) {
        let logPath = "/tmp/speaktype_debug.log"
        let logEntry = Self.flowLogLine(
            message, date: Date(), uptime: ProcessInfo.processInfo.systemUptime)
        if let data = logEntry.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: logPath) {
                if let handle = FileHandle(forWritingAtPath: logPath) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    handle.closeFile()
                }
            } else {
                FileManager.default.createFile(atPath: logPath, contents: data)
            }
        }
    }

    /// One flow-log line. The uptime has millisecond precision so the time
    /// between two steps (hotkey up → transcribed → delivered) can be read
    /// straight off the log; the wall clock alone only resolves seconds.
    static func flowLogLine(_ message: String, date: Date, uptime: TimeInterval) -> String {
        "[\(date)] [t=\(String(format: "%.3f", uptime))] \(message)\n"
    }

    private func processRecording(_ recording: StoppedRecording) async {
        debugLog("processRecording started")
        // Taken here so every way out of this function drops the detector,
        // which stops it reading the finished recording.
        let detector = languageDetector
        languageDetector = nil
        do {
            // Ensure model is loaded before transcribing
            if !whisperService.isReadyToTranscribe(variant: selectedModel) {
                debugLog("Loading model: \(selectedModel)")
                await MainActor.run { statusMessage = "Warming up model — first use is slower..." }
                do {
                    try await whisperService.loadModel(variant: selectedModel)
                    debugLog("Model loaded successfully")
                } catch {
                    debugLog("Model load failed: \(error.localizedDescription)")
                    let loadError = error.localizedDescription
                    await MainActor.run {
                        statusMessage = loadError
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            self.isProcessing = false
                            self.onCancel?()
                        }
                    }
                    return
                }
            }

            debugLog("Starting transcription...")
            // If user has already cancelled (pressed Escape), skip transcription UI updates
            // but still run the transcription in the background to save to history
            if !cancelCommit {
                await MainActor.run { statusMessage = "Transcribing..." }
            }
            let text: String
            switch recording {
            case .captured(let captured):
                text = try await whisperService.transcribe(
                    samples: captured.samples, language: await languageForCapturedDictation(detector))
            case .file(let url):
                text = try await whisperService.transcribe(
                    audioFile: url,
                    language: LanguagePreferences.effectiveLanguage(forModel: selectedModel))
            }
            debugLog("Transcription result: \(text.prefix(50))...")

            guard !text.isEmpty else {
                debugLog("Empty text, cancelling")
                await MainActor.run {
                    statusMessage = "No speech detected"
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        self.isProcessing = false
                        self.onCancel?()
                    }
                }
                return
            }

            // Read what the history entry needs before delivering: once
            // `isProcessing` clears, the next dictation may change both.
            let modelName =
                AIModel.availableModels.first(where: { $0.variant == selectedModel })?.name
                ?? selectedModel
            let detectedLanguage = whisperService.lastDetectedLanguage

            // Deliver first. History bookkeeping (reading the duration back
            // from disk, queueing the write) must not delay the paste.
            debugLog("Calling onCommit...")
            await MainActor.run {
                if !cancelCommit {
                    onCommit?(text)
                }
                isProcessing = false

                // If we cancelled by dismissing early, the window might already be closed,
                // but if we waited for it (e.g. short transcription), close it now.
                if cancelCommit {
                    onCancel?()
                }
            }

            let duration: TimeInterval
            let audioFileURL: URL?
            switch recording {
            case .captured(let captured):
                duration = captured.duration
                audioFileURL = await captured.file.value
            case .file(let url):
                duration = await getAudioDuration(url: url)
                audioFileURL = url
            }
            HistoryService.shared.addItem(
                transcript: text,
                duration: duration,
                audioFileURL: audioFileURL,
                modelUsed: modelName,
                transcriptionTime: nil,
                detectedLanguage: detectedLanguage
            )
            debugLog("onCommit called successfully")
        } catch {
            debugLog("Error: \(error.localizedDescription)")
            await MainActor.run {
                statusMessage = "Transcription failed"
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    self.isProcessing = false
                    self.onCancel?()
                }
            }
        }
    }

    private func getAudioDuration(url: URL) async -> TimeInterval {
        let asset = AVURLAsset(url: url)
        do {
            let duration = try await asset.load(.duration)
            return CMTimeGetSeconds(duration)
        } catch {
            return 0
        }
    }

    private func spokenLanguageDisplayName(for code: String) -> String {
        LanguagePreferences.displayName(for: code)
    }
}

// MARK: - Helper Shapes & Views

struct HorizontalWave: Shape {
    var phase: CGFloat
    var amplitude: CGFloat
    var frequency: CGFloat

    // Allow animation of phase, amplitude, AND frequency
    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(phase, AnimatablePair(amplitude, frequency)) }
        set {
            phase = newValue.first
            amplitude = newValue.second.first
            frequency = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        let midHeight = height / 2

        // Start at left middle
        path.move(to: CGPoint(x: 0, y: midHeight))

        for x in stride(from: 0, through: width, by: 1) {
            let relativeX = x / width

            // Sine wave formula: y = A * sin(kx - wt)
            // k = 2pi * frequency (cycles across width)
            // wt = phase
            let sine = sin((relativeX * .pi * 2 * frequency) - phase)

            let y = midHeight + sine * amplitude

            path.addLine(to: CGPoint(x: x, y: y))
        }

        return path
    }
}

struct ChevronShape: Shape {
    let pointsUp: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()

        if pointsUp {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }

        return path
    }
}

struct DoubleChevronIcon: View {
    let color: Color

    var body: some View {
        VStack(spacing: 1) {
            ChevronShape(pointsUp: true)
                .stroke(
                    color,
                    style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 7, height: 4)

            ChevronShape(pointsUp: false)
                .stroke(
                    color,
                    style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 7, height: 4)
        }
        .frame(width: 8, height: 10)
    }
}

struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode
    var cornerRadius: CGFloat = 0

    func makeNSView(context: Context) -> NSVisualEffectView {
        let visualEffectView = NSVisualEffectView()
        visualEffectView.material = material
        visualEffectView.blendingMode = blendingMode
        visualEffectView.state = .active

        visualEffectView.wantsLayer = true
        visualEffectView.layer?.cornerRadius = cornerRadius
        visualEffectView.layer?.masksToBounds = true

        return visualEffectView
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.layer?.cornerRadius = cornerRadius
    }
}

// MARK: - Key Event Handler

struct KeyEventHandlerView: NSViewRepresentable {
    let onEscape: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = KeyCaptureView()
        view.onEscape = onEscape
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let view = nsView as? KeyCaptureView {
            view.onEscape = onEscape
            DispatchQueue.main.async {
                view.window?.makeFirstResponder(view)
            }
        }
    }

    class KeyCaptureView: NSView {
        var onEscape: (() -> Void)?

        override var acceptsFirstResponder: Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.window?.makeFirstResponder(self)
            }
        }

        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 {  // Escape key
                onEscape?()
            } else {
                super.keyDown(with: event)
            }
        }
    }
}
