# Proposal

## Why

The selected model only starts loading when the recorder panel is created, and the panel is created on the first hotkey press. So the first dictation after launch waits for the load whenever the recording is shorter than the load. Measured on an M4 Pro with whisper.cpp and large-v3-turbo, the load takes about 0.5 s on a normal launch and about 8 s on the first launch after an install, because Metal compiles whisper.cpp's shader library from source once and then caches it.

## What Changes

- The app starts loading the selected model as soon as it has launched, in the background, instead of waiting for the first hotkey press.
- The panel's own warm-up stays as a second attempt. It joins a launch load that is still running, does nothing when the model is already loaded, and retries when the launch load failed.
- Out of scope:
  - A warm-up inference pass after the load. It saves about 550 ms on the first dictation of a first-ever launch only, and costs about 0.6 s of GPU time on every launch.
  - Shipping a precompiled Metal library to remove the one-time 8 s shader compile.
  - Keeping the microphone warm or buffering audio before the hotkey.
  - Any change to how a model is loaded, validated or switched.

Stored data: untouched. The change reads the existing UserDefaults key `selectedModelVariant` and writes nothing. No database, journal, recording or model file changes.

Engines: both. The launch load goes through the same load path as every other load, so it uses whichever engine `transcriptionEngine` selects. With WhisperKit the load is much longer, and starting it at launch helps for the same reason.

Cost: the model's memory (about 1.8 GB resident for large-v3-turbo under whisper.cpp) is held from launch instead of from the first hotkey press. It was already held for the rest of the session after the first dictation.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `transcription`: adds the requirement that the selected model starts loading at launch.
- `dictation-session`: the panel's warm-up now usually finds the model loaded or loading; its first-dictation scenario changes to say so.

## Impact

- `speaktype/App/AppDelegate.swift`: starts the launch load.
- `speaktype/Services/ModelPreload.swift` (new): owns "load the selected model ahead of the first dictation", used by the app delegate and by the recorder panel.
- `speaktype/Views/Overlays/MiniRecorderView.swift`: its warm-up calls the shared preload instead of its own copy.
- `speaktypeTests/ModelPreloadTests.swift` (new).
