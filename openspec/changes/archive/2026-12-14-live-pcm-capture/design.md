# Design

## CapturedPCM: the live audio seam

`CapturedPCM` (`speaktype/Services/CapturedPCM.swift`) holds one recording's audio as 16 kHz mono Float32. It is a `nonisolated final class`, `Sendable`, guarded by an unfair lock: the capture queue appends, and any thread may read while the recording runs.

- Write side: `append(_: CMSampleBuffer)` and `append(_: AVAudioPCMBuffer)`. An `AVAudioConverter` resamples and downmixes from whatever the device delivers; it is rebuilt if the device format changes mid-recording.
- Read side: `sampleCount`, `duration`, `samples()` and `samples(from:)` for incremental readers.
- `finish()` drains what the resampler is still holding (about 70 ms at 44.1 kHz, a few samples at 48 kHz). The recorder calls it on the capture queue when a recording stops; a live reader lags by that tail until then.
- Multi-channel input is averaged to mono. `AVAudioConverter`'s own channel reduction keeps only the first channel.

`AudioRecordingService` (main actor) creates a fresh `CapturedPCM` synchronously in `startRecording`, before the capture session is started, and exposes it as `currentCapture` until the next recording starts. This is the seam later changes read live audio from; they depend on `CapturedPCM`'s read side, not on the recorder's internals.

## Start

The 0.3 second `Thread.sleep` after `AVCaptureSession.startRunning()` goes: `startRunning` already blocks until the session runs. Buffers are appended to `CapturedPCM` whenever `isRecording` is set and the service is not stopping, whether or not the file writer exists yet. The WAV may therefore start a few milliseconds after the in-memory audio does.

## Stop

`stopRecording()` is split, behaviour unchanged, into: mark stopped; detach (one hop through the capture queue that takes the writer off the service, so it sees every buffer delivered before the stop); finalise (finish the writer, check the file, stop the session).

`stopRecordingCapturingSamples()` reuses the first two steps, returns a `CapturedRecording` (the samples, plus a `Task` that resolves to the checked file URL), and lets finalisation run in the background. It does not pad to 0.5 seconds. Finalisation stops the capture session only if no new recording has started meanwhile.

## Transcription

`WhisperCppEngine.transcribe(audioFile:)` becomes decode + `transcribe(samples:)`. `WhisperService.transcribe(samples:language:)` is whisper.cpp only and returns an empty transcript for under 0.1 seconds of audio. `WhisperService.acceptsCapturedSamples` tells `MiniRecorderView` which stop to use; the view keeps one `processRecording` for both, switching on a small enum. The history entry uses `CapturedRecording.duration` and the awaited file URL (nil when the check fails).

## Testing

- Unit tests: `CapturedPCM` (resampling length, passthrough, format change, incremental reads, concurrent append/read) and `WhisperService.transcribe(samples:)` guards.
- Manual check: everything that needs a microphone.
