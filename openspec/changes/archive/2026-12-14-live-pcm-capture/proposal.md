# Proposal

## Why

Three things in audio capture cost time or disk for nothing:

- Recording starts with a fixed 0.3 second sleep after the capture session is up, and audio delivered before the file writer exists is dropped. The panel already shows the meter, so the first word of a dictation can be lost.
- A hotkey dictation waits for the WAV file to be finalised, reopened and decoded, and for the microphone to shut down, before whisper.cpp sees any audio. A recording shorter than 0.5 seconds is also padded to 0.5 seconds first.
- Every recording is written a second time as 4-second segment files in `Chunks/`. Nothing reads them and nothing deletes them.

Keeping the audio in memory as it arrives also gives later work (language detection while recording, streaming) a place to read live audio from.

## What Changes

- **BREAKING (on disk only):** stop writing 4-second segment files. Removes the segment writer, `chunkPublisher` and the unused `WhisperService.transcribeChunk`.
- While recording, keep the audio in memory as 16 kHz mono 32-bit float, from the first buffer the microphone delivers. It can be read while the recording is still running.
- Remove the fixed 0.3 second wait at the start of a recording.
- whisper.cpp hotkey dictation transcribes the in-memory audio as soon as recording stops. The WAV file is still written and checked, in the background, and is attached to the history entry. There is no 0.5 second padding on this path; under 0.1 seconds of audio shows "No speech detected".
- Out of scope:
  - WhisperKit dictation and the in-app recorders on the Dashboard and Transcribe Audio screens: they still stop to a finalised, checked file with the 0.5 second minimum.
  - Keeping the microphone on between recordings, or any pre-roll buffer. The owner said no.
  - Detecting the language while recording, and streaming transcription (later changes that read the in-memory audio).

Stored data: recording files keep their name, folder and format. History entries are unchanged, except that a whisper.cpp dictation whose file fails the check is now saved without an audio file instead of not being transcribed at all. Existing files in `~/Library/Application Support/SpeakType/Chunks/` are left where they are; the app no longer adds to the folder, and the owner can delete it by hand. No UserDefaults key changes.

Engines: the in-memory transcription path is whisper.cpp only. Removing the segment files and the start delay affects both.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `audio-capture`: no segment files, audio kept in memory while recording, no fixed start delay, the minimum length and file check narrowed to the file-based stop.
- `dictation-session`: whisper.cpp dictation transcribes from memory without waiting for the file.

## Impact

- `AudioRecordingService`, a new `CapturedPCM` type, `WhisperCppEngine`, `WhisperService`, `MiniRecorderView`.
- Memory: 64 KB per second of recording (about 230 MB for an hour-long dictation).
- Risk: capture start and stop need a real microphone, which agents do not have. Manual check on the owner's Mac.
