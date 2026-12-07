# Tasks

## 1. Refactor (behaviour unchanged)

- [ ] 1.1 Add `RecordingStorage.recordingsDirectory()` and make `AudioRecordingService` use it; unit tests stay green.

## 2. Durable imported recordings

- [ ] 2.1 Add `RecordingStorage.importCopy(of:into:)` copying to `imported-<UUID>-<name>` in Recordings, with unit tests: same name twice gives two files, original untouched, folder created.
- [ ] 2.2 Add `FileTranscriptionOutcome` with unit tests for transcript, empty transcript and failure.
- [ ] 2.3 `TranscribeAudioView`: import picked and dropped files with `RecordingStorage`, show copy failures and transcription failures as errors without Copy and Paste, show the cleaned transcript, show "No speech detected" for an empty result.

## 3. Manual check

- [ ] 3.1 On the owner's Mac: transcribe `memo.m4a` from two different folders; both History entries play their own audio. Drop a file that can't be read; an error appears. Check the error has no Copy or Paste buttons.
