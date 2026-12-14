# Design

## Focus handoff

A new value type, `FocusHandoff` (`speaktype/Services/FocusHandoff.swift`, main actor), owns the decision of when the paste target is ready. It takes three closures: is the target frontmost, activate the target, and sleep. `MiniRecorderWindowController.handleCommit` builds one for the app that was in front at the hotkey press and awaits it before posting ⌘V.

- Already frontmost: return at once. No activation, no sleep.
- Otherwise: activate, then check every 10 ms until the target is frontmost or 50 checks (0.5 seconds) have passed, then sleep 50 ms.
- The timeout is counted in polls, not read from a clock, so the unit tests are deterministic with a fake sleep.
- No target app recorded: paste immediately.

"Frontmost" is `NSWorkspace.shared.frontmostApplication` compared by process identifier. The 50 ms settle is a judgement, not a measurement: agents cannot measure focus switches on the build machine.

## Deliver before saving

`MiniRecorderView.processRecording` calls `onCommit` (or closes the panel for a cancelled dictation) and only then reads the duration and calls `HistoryService.addItem`. Both still run inside the same `TranscriptionLifecycle` operation, so quitting still waits for the history entry.

## Flow log

`MiniRecorderView.debugLog` adds `[t=<seconds>.<milliseconds>]` from `ProcessInfo.systemUptime` after the existing wall-clock stamp. `handleCommit` logs the focus wait to the unified log (`AppLogger.transcription`).

## Testing

- `FocusHandoff` is covered by unit tests with fake closures.
- The order of delivery and history, the log format, and whether ⌘V lands are UI and permission behaviour: manual check on the owner's Mac.
