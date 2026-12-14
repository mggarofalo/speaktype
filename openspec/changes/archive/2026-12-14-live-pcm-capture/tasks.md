# Tasks

## 1. Refactor (behaviour unchanged except the removed segment files)

- [x] 1.1 Delete the segment writer, `chunkPublisher`, `chunkDuration`, `shouldRotateChunk` and its tests, and `WhisperService.transcribeChunk`. Verify the app and tests build and nothing references them.
- [x] 1.2 Split `AudioRecordingService.stopRecording` into mark-stopped, detach and finalise steps with the same behaviour. Verify the app and tests build.
- [x] 1.3 Split `WhisperCppEngine.transcribe(audioFile:)` into decode plus `transcribe(samples:)`, and factor `WhisperService`'s whisper.cpp branch into a helper. Verify the app and tests build.

## 2. Behaviour

- [x] 2.1 Add `CapturedPCM` with `CapturedPCMTests` (48 kHz → 16 kHz length, 16 kHz passthrough, stereo averaged to mono, the resampler tail released at stop, format change, incremental and concurrent reads).
- [x] 2.2 In `AudioRecordingService`, create a `CapturedPCM` per recording, expose it as `currentCapture`, append every buffer to it, and remove the 0.3 second start sleep.
- [x] 2.3 Add `stopRecordingCapturingSamples()` returning `CapturedRecording`, with finalisation in the background and no minimum-length wait.
- [x] 2.4 Add `WhisperService.transcribe(samples:language:)` and `acceptsCapturedSamples`, with tests for the not-loaded and too-short guards.
- [x] 2.5 Make `MiniRecorderView` use the samples path for whisper.cpp and take the history entry's duration and file from the captured recording.
- [x] 2.6 Run `openspec validate live-pcm-capture --strict`. Verify it reports no errors.

## 3. Manual check on the owner's Mac

- [ ] 3.1 Run `make test-unit`. With whisper.cpp: dictate a sentence starting to speak the instant the meter appears and confirm the first word is transcribed; tap the hotkey and confirm "No speech detected"; dictate twice in quick succession and confirm both land and both recordings play from History; cancel a dictation and confirm no file is left in `Recordings/`; confirm the microphone indicator turns off after each dictation and that no new files appear in `Chunks/`. With WhisperKit: confirm a dictation still works. On the Dashboard and Transcribe Audio screens: confirm recording still works. With a Bluetooth headset or other non-48 kHz microphone: confirm a dictation transcribes correctly.
