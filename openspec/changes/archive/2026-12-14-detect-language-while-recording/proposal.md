# Proposal

## Why

On "Auto-detect", whisper.cpp identifies the language as part of the decode that starts when the hotkey is released. That step is a full extra encoder pass. On large-v3-turbo it adds about 0.5 s to every dictation (measured: 0.6 s for a decode with the language given, 1.2 to 1.3 s on auto-detect), and the user waits for all of it.

The language is knowable long before the hotkey is released. Detecting it once while the user is still speaking moves that half second into time they are not waiting.

## What Changes

- A dictation on "Auto-detect" with the whisper.cpp engine asks the engine for the language once, as soon as 1.5 seconds of speech have been captured, and decodes with that language when the hotkey is released.
- When the detection cannot be trusted or never ran, the dictation is decoded with auto-detect exactly as today: under 1.5 seconds of speech, a guess below 50% probability, a failed detection, or a model that had not finished loading.
- `WhisperCPPContext` gains `detectLanguage(samples:threads:)`, which calls `whisper_lang_auto_detect` directly. It does not use the `detect_language` flag that AGENTS.md forbids.
- Out of scope:
  - Dictations with a language chosen, and English-only models. They never auto-detect.
  - The WhisperKit engine, re-transcribing from History, and the Transcribe Audio and Dashboard recorders. They keep decoding with auto-detect.
  - Any setting to turn this off, and any change to what the panel shows.
  - Cutting or decoding the audio itself while recording.
  - Capturing live samples. This change builds on the in-memory capture added by the change it is stacked on.

Stored data: untouched. No database, journal, recording, model file or UserDefaults key changes. History entries keep recording the language the dictation was decoded in, which is now the detected one.

Engines: whisper.cpp only. WhisperKit is unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spoken-language`: adds detection of the language while recording for dictations on "Auto-detect".
- `transcription`: the whisper.cpp decoding requirement now allows a dictation on "auto" to be decoded with the language detected during recording.

## Impact

- `Vendor/WhisperCPP`: new `detectLanguage` on `WhisperCPPContext`.
- `speaktype/Services`: new `LiveLanguageDetection.swift`; `WhisperCppEngine` and `WhisperService` gain `detectLanguage(samples:)`.
- `speaktype/Views/Overlays/MiniRecorderView.swift`: starts a detector with each auto-detect dictation and uses its answer at stop.
- GPU: one extra pass of about 0.5 s during each auto-detect dictation longer than 1.5 s of speech, in place of the same pass after it.
