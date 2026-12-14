# Design

## Context

`MiniRecorderWindowController` builds the recorder panel lazily, in `startRecording()`. `MiniRecorderView.initializedService()` runs from the panel's `onAppear`, and it is the only place that preloads the model. Nothing loads a model at launch. `WhisperService.loadModel(variant:)` is already safe to call more than once: a second request for the same engine and model joins the running load, and a request for a model that is already active returns at once.

## Goals / Non-Goals

**Goals:**

- Start the load at launch so the first dictation does not wait for it.
- Keep one piece of code that knows how to preload the selected model.

**Non-Goals:**

- Changing load coordination, model validation or the panel's status messages.
- A warm-up inference pass, a precompiled Metal library, or a warm microphone.

## Decisions

**`ModelPreload` owns the preload.** A new main-actor `enum ModelPreload` in `speaktype/Services/ModelPreload.swift` has one static function, `start`. It reads `selectedModelVariant` from UserDefaults, returns without doing anything when it is empty, and otherwise runs `WhisperService.loadModel(variant:)` inside `TranscriptionLifecycle.perform`, so quitting during the load waits for it as it does today. A failed load is reported to an optional log closure and otherwise ignored. The service, the defaults and the lifecycle are parameters with production defaults, so unit tests can pass a `WhisperService` built with the existing loader seam.

The alternative was to copy the five lines from `MiniRecorderView` into `AppDelegate`. That leaves two copies of the same knowledge (which key holds the selection, that failures are only logged, that the work is registered with the lifecycle).

**`AppDelegate.applicationDidFinishLaunching` calls it**, after the defaults are registered. It runs on the main actor and does not block launch: the load is a task, and the whisper.cpp load itself runs on the `WhisperCppEngine` actor.

**The panel keeps calling it.** `MiniRecorderView.initializedService()` calls `ModelPreload.start` with its flow-log closure. This is the retry when the launch load failed, for example because the model was not downloaded yet at launch.

**No launch load in the unit-test host.** The unit tests run inside the app, so the app delegate's launch code runs on every `make test-unit`. `AppDelegate` skips the launch load when `XCTestConfigurationFilePath` is set. Otherwise each test run would load the owner's real model, and the host would exit without `applicationShouldTerminate`, which is what frees the whisper.cpp context before ggml's Metal teardown asserts (AGENTS.md, "Free the context before the process exits").

## Risks / Trade-offs

- Memory is held from launch → accepted; it was already held from the first dictation to quit, and loading on demand is the cost this change removes.
- While the launch load runs, `WhisperService.isLoading` is true, so a panel opened in that window shows "Warming up model..." → this is the existing behaviour during the panel's own warm-up, only earlier and usually over before the first hotkey press.
- A different model requested while the launch load runs fails with "Model loading already in progress" → existing rule for any running load; the window is about half a second under whisper.cpp.

## Testing

Unit tests cover `ModelPreload` on extracted logic: it loads the selected model, does nothing with no selection, and swallows and reports a failed load. That the load really starts at launch in the running app is a manual check, because unit tests do not launch the app delegate's launch path with a real model.
