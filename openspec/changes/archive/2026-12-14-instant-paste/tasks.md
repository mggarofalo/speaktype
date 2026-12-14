# Tasks

## 1. Refactor (behaviour unchanged)

- [x] 1.1 Extract the "reactivate the target app, then wait" step of `MiniRecorderWindowController.handleCommit` into a `FocusHandoff` type with injected frontmost check, activation and sleep, still waiting a fixed 0.5 seconds. Verify the app and tests build.

## 2. Behaviour

- [x] 2.1 Make `FocusHandoff` return at once when the target is already frontmost, and otherwise activate, poll every 10 ms for at most 0.5 seconds, then settle 0.05 seconds. Add `FocusHandoffTests` covering already-frontmost, becomes-frontmost and never-frontmost. Verify the tests build and pass under `make test-unit`.
- [x] 2.2 Log the focus wait from `handleCommit` to `AppLogger.transcription`.
- [x] 2.3 In `MiniRecorderView.processRecording`, deliver the text before reading the duration and saving the history entry.
- [x] 2.4 Add `[t=<uptime>]` with millisecond precision to `debugLog` lines, with `FlowLogTests` for the line format.
- [x] 2.5 Run `openspec validate instant-paste --strict`. Verify it reports no errors.

## 3. Manual check on the owner's Mac

- [ ] 3.1 Run `make test-unit`. Then dictate into TextEdit, a browser text field, a terminal and Slack or Messages: the text must land every time, and feel immediate once "Transcribing..." ends. Click another app while "Transcribing..." shows and confirm the text still lands in the original app. Copy an image first and confirm it is back on the clipboard afterwards. Press Escape during a dictation and confirm nothing is pasted but the entry appears in History. In Toggle mode with a small, fast model, stop with a modifier hotkey still held for a moment and confirm a plain paste lands. Check `/tmp/speaktype_debug.log` lines carry `[t=…]`.
