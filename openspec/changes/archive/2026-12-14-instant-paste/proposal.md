# Proposal

## Why

After a dictation is transcribed, the app waits a fixed 0.5 seconds before pasting, in case the target app needs time to take focus. The recorder is a non-activating panel, so the target app normally never lost focus and the wait buys nothing. On a short dictation that wait is about a third of the time between releasing the hotkey and seeing the text. The app also saves the history entry, including reading the recording's duration back from disk, before it delivers the text.

## What Changes

- Paste as soon as the target app is frontmost. When it already is, there is no wait. When it is not, the app reactivates it and waits only until it is frontmost (0.5 seconds at most), plus a 0.05 second settle.
- Deliver the transcript first, then save the history entry.
- Flow log lines gain the system uptime with millisecond precision, so the time between steps can be read from the log. The paste path logs how long the focus wait took.
- Out of scope:
  - Audio capture, the start-of-recording delay and the minimum recording length (a separate change).
  - The 1 second wait before the clipboard is restored, and the clipboard-only path without Accessibility.
  - Keeping the microphone warm between dictations.

Stored data: untouched. History entries have the same fields and values; only the moment they are saved moves. No database, journal, recording, model file or UserDefaults key changes.

Engines: both whisper.cpp and WhisperKit, since delivery and history happen after either engine returns.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `transcript-delivery`: the fixed 0.5 second wait before ⌘V becomes a wait for the target app to be frontmost.
- `dictation-session`: a successful transcription is delivered before its history entry is saved; flow log lines carry millisecond uptime.

## Impact

- `MiniRecorderWindowController.handleCommit`, a new `FocusHandoff` type, `MiniRecorderView.processRecording` and `debugLog`.
- Risk: an app that reports itself frontmost before it can accept key events could miss the ⌘V. The 0.05 second settle covers the reactivation case; the already-frontmost case has had focus for the whole dictation. Needs a manual check on the owner's Mac.
