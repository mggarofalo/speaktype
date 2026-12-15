import Foundation

/// What the Transcribe Audio screen shows after a file is processed. Only a
/// transcript gets Copy and Paste; failures are shown as errors.
enum FileTranscriptionOutcome: Equatable {
    case transcript(String)
    case failure(String)

    static let noSpeechMessage = "No speech detected"

    /// Cleans raw engine text the same way History does, so the screen and the
    /// saved entry match. An empty result is a failure, not a blank transcript.
    static func from(rawTranscript: String) -> FileTranscriptionOutcome {
        let cleaned = WhisperService.normalizedTranscription(from: rawTranscript)
        return cleaned.isEmpty ? .failure(noSpeechMessage) : .transcript(cleaned)
    }

    static func importFailure(fileName: String, error: Error) -> FileTranscriptionOutcome {
        .failure("Couldn't import \(fileName): \(error.localizedDescription)")
    }
}
