# Tasks

## 1. Refactor (behaviour unchanged)

- [x] 1.1 Add `ModelPreload` in `speaktype/Services/ModelPreload.swift` and make `MiniRecorderView.initializedService()` call it instead of its own copy of the preload. Add `speaktypeTests/ModelPreloadTests.swift`: it loads the selected model, does nothing with no selection, and reports but does not throw a failed load. Verify with `make test-unit`.

## 2. Load at launch

- [x] 2.1 Call `ModelPreload.start()` from `AppDelegate.applicationDidFinishLaunching`, after the defaults are registered. Verify with a Release build and `make test-unit`.

## 3. Manual check on the owner's Mac

- [ ] 3.1 Quit SpeakType, start `make logs`, launch the app and do not press the hotkey. Verify "Launch preload: Initializing WhisperService with model: …" and "whisper.cpp model loaded in …s" lines appear within a few seconds of launch.
- [ ] 3.2 Then press the hotkey and dictate one short phrase. Verify the panel never shows "Warming up model..." and `/tmp/speaktype_debug.log` has no "Loading model:" line for that dictation.
- [ ] 3.3 Quit, delete nothing, relaunch and press the hotkey at once (within half a second). Verify the dictation still completes and only one "model loaded" line is logged.
