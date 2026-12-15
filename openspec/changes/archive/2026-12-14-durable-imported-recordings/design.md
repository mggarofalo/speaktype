# Design

## Ownership

- `RecordingStorage` (new, `speaktype/Services/RecordingStorage.swift`, `nonisolated` enum with static functions): the one place that knows the Recordings folder (`recordingsDirectory()`) and how an imported file is copied into it (`importCopy(of:into:)`). Pure file-system work with an injectable directory, so it is unit-tested against a temporary folder.
- `AudioRecordingService` uses `RecordingStorage.recordingsDirectory()` instead of its private copy. Behaviour unchanged.
- `FileTranscriptionOutcome` (new, `speaktype/Models/FileTranscriptionOutcome.swift`, main-actor value type, since it uses `WhisperService`'s clean-up): maps a transcription result to what the screen shows — `.transcript(cleaned)` or `.failure(message)`, where an empty transcript is the failure "No speech detected". Unit-tested.
- `TranscribeAudioView` (main actor) keeps orchestration: picker and drop call `RecordingStorage.importCopy`, show a failure when it throws, and render the outcome. A dropped file's temporary URL is only valid inside the `loadFileRepresentation` callback, so the copy happens there, off the main actor, and only the result hops to the main actor.

## Naming

`imported-<UUID>-<original file name>`. The UUID guarantees uniqueness without checking the folder; keeping the original name makes the file recognisable in Finder.

## Testing

Copying and the outcome mapping are unit-tested. The picker, drop and on-screen layout can't be driven by UI tests here, so a manual check task covers them.
