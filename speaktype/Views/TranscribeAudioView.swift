import SwiftUI
import AVFoundation
import CoreMedia
import UniformTypeIdentifiers

struct TranscribeAudioView: View {
    @StateObject private var audioRecorder = AudioRecordingService()
    private var whisperService: WhisperService { WhisperService.shared }
    @AppStorage("selectedModelVariant") private var selectedModel: String = ""
    @AppStorage("transcriptionLanguage") private var transcriptionLanguage: String = "auto"
    @State private var outcome: FileTranscriptionOutcome?
    @State private var isTranscribing = false
    /// A dropped file is being copied; new input waits until it is handed off.
    @State private var isImporting = false
    @State private var showFileImporter = false
    
    private var acceptsNewInput: Bool {
        !isTranscribing && !isImporting && !audioRecorder.isRecording && !TranscriptionLifecycle.shared.isTerminating
    }

    var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(spacing: 12) {
                Text("Transcribe Audio")
                    .font(Typography.displayLarge)
                    .foregroundStyle(Color.textPrimary)
                
                Text("Upload an audio or video file to transcribe")
                    .font(Typography.bodyMedium)
                    .foregroundStyle(Color.textSecondary)
            }
            .padding(.top, 32)
            
            // Main Drop Zone / Action Area
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(style: StrokeStyle(lineWidth: 2, dash: [8]))
                    .foregroundStyle(Color.border)
                    .frame(maxWidth: .infinity, maxHeight: 360)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard acceptsNewInput else { return }
                        showFileImporter = true
                    }
                    .onDrop(of: [.audio, .movie, .fileURL], isTargeted: nil) { providers in
                        guard acceptsNewInput else { return false }
                        validateAndTranscribe(providers: providers)
                        return true
                    }
                
                VStack(spacing: 20) {
                    Image(systemName: "arrow.down.doc")
                        .font(.system(size: 40))
                        .foregroundStyle(Color.textMuted)
                    
                    Text("Drop audio or video file here")
                        .font(Typography.headlineSmall)
                        .foregroundStyle(Color.textPrimary)
                    
                    Button(action: {
                        guard acceptsNewInput else { return }
                        showFileImporter = true
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                            Text("Upload Audio File")
                        }
                    }
                    .buttonStyle(.stSecondary)
                    .disabled(!acceptsNewInput)
                    
                    Text("or")
                        .font(Typography.bodySmall)
                        .foregroundStyle(Color.textMuted)
                    
                    if audioRecorder.isRecording {
                        Button(action: {
                            stopAndTranscribeRecording()
                        }) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 8, height: 8)
                                Text("Stop Recording")
                            }
                            .font(Typography.bodyMedium)
                            .frame(minWidth: 140)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(Color.accentError)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    } else if isTranscribing || isImporting {
                        VStack(spacing: 8) {
                            ProgressView()
                            Text("Transcribing...")
                                .font(Typography.bodySmall)
                                .foregroundStyle(Color.textSecondary)
                        }
                    } else {
                        Button(action: {
                            guard acceptsNewInput else { return }
                            audioRecorder.startRecording()
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "mic.fill")
                                Text("Start Recording")
                            }
                        }
                        .buttonStyle(.stPrimary)
                    }
                }
            }
            .padding(.horizontal, 24)
            
            // Transcription Result
            switch outcome {
            case .transcript(let transcribedText):
                VStack(alignment: .leading, spacing: 12) {
                    Text("Transcription")
                        .font(Typography.headlineSmall)
                        .foregroundStyle(Color.textPrimary)
                    
                    ScrollView {
                        Text(transcribedText)
                            .font(Typography.bodyMedium)
                            .foregroundStyle(Color.textPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                    }
                    .frame(height: 120)
                    .background(Color.bgHover)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    
                    HStack(spacing: 12) {
                        Button(action: {
                            ClipboardService.shared.copy(text: transcribedText)
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.on.doc")
                                Text("Copy")
                            }
                        }
                        .buttonStyle(.stSecondary)
                        
                        Button(action: {
                            ClipboardService.shared.paste()
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.on.clipboard")
                                Text("Paste")
                            }
                        }
                        .buttonStyle(.stSecondary)
                    }
                }
                .themedCard()
                .padding(.horizontal, 24)
            case .failure(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(Typography.bodyMedium)
                    .foregroundStyle(Color.accentError)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .themedCard()
                    .padding(.horizontal, 24)
            case nil:
                EmptyView()
            }
            
            Spacer()
        }
        .background(Color.clear)
        .onReceive(NotificationCenter.default.publisher(for: .finishRecordingForTermination)) { _ in
            if audioRecorder.isRecording { stopAndTranscribeRecording() }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.audio, .movie],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    handleFileSelection(url: url)
                }
            case .failure(let error):
                outcome = .failure(error.localizedDescription)
            }
        }

    }
    
    private func handleFileSelection(url: URL) {
        guard acceptsNewInput else { return }
        // The picker grants security-scoped access only while we hold it, so
        // copy into the app's own Recordings folder now and transcribe that.
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer { if didStartAccessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let copy = try RecordingStorage.importCopy(
                of: url, into: RecordingStorage.recordingsDirectory())
            startTranscription(url: copy)
        } catch {
            outcome = .importFailure(fileName: url.lastPathComponent, error: error)
        }
    }
    
    private func validateAndTranscribe(providers: [NSItemProvider]) {
        guard acceptsNewInput else { return }
        guard let provider = providers.first(where: {
            $0.hasItemConformingToTypeIdentifier(UTType.audio.identifier)
                || $0.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
        }) else { return }
        let fallbackName = provider.suggestedName ?? "the dropped file"
        isImporting = true
        // The provider's URL is deleted when this callback returns, so the copy
        // has to happen inside it.
        provider.loadFileRepresentation(forTypeIdentifier: UTType.content.identifier) { url, error in
            let result: Result<URL, Error>
            let fileName = url?.lastPathComponent ?? fallbackName
            if let url {
                result = Result {
                    try RecordingStorage.importCopy(
                        of: url, into: RecordingStorage.recordingsDirectory())
                }
            } else {
                result = .failure(error ?? CocoaError(.fileReadUnknown))
            }
            DispatchQueue.main.async {
                isImporting = false
                switch result {
                case .success(let copy):
                    startTranscription(url: copy)
                case .failure(let error):
                    outcome = .importFailure(fileName: fileName, error: error)
                }
            }
        }
    }
    
    private func stopAndTranscribeRecording() {
        guard !isTranscribing, !TranscriptionLifecycle.shared.isTerminating else { return }
        isTranscribing = true
        TranscriptionLifecycle.shared.perform {
            defer { isTranscribing = false }
            if let url = await audioRecorder.stopRecording() {
                await transcribeAndSave(url: url)
            }
        }
    }

    private func startTranscription(url: URL) {
        // Recheck after an asynchronous drop callback: capture may have started.
        guard acceptsNewInput else { return }
        isTranscribing = true
        outcome = nil
        TranscriptionLifecycle.shared.perform {
            defer { isTranscribing = false }
            await transcribeAndSave(url: url)
        }
    }

    private func transcribeAndSave(url: URL) async {
        do {
            let variant = selectedModel.isEmpty ? whisperService.currentModelVariant : selectedModel
            guard !variant.isEmpty else { throw WhisperService.TranscriptionError.modelNotDownloaded }
            if !whisperService.isReadyToTranscribe(variant: variant) {
                try await whisperService.loadModel(variant: variant)
            }
            let raw = try await whisperService.transcribe(audioFile: url, language: transcriptionLanguage)
            let result = FileTranscriptionOutcome.from(rawTranscript: raw)
            if case .transcript(let text) = result {
                let duration = try await getAudioDuration(url: url)
                HistoryService.shared.addItem(transcript: text, duration: duration, audioFileURL: url)
            }
            outcome = result
        } catch {
            outcome = .failure(error.localizedDescription)
        }
    }

    private func getAudioDuration(url: URL) async throws -> TimeInterval {
        // Async duration check using AVURLAsset
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        return CMTimeGetSeconds(duration)
    }
}
