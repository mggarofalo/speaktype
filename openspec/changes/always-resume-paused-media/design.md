# Design

- `MediaPlaybackService` (main actor by the target default; AppleScript runs on a global queue):
  - `isRecordingActive` (new, private): set by `pauseForRecording()`, cleared by `resumeAfterRecording()`.
  - `recordPaused(_:) -> [Player]` (new, internal, synchronous): called on the main actor when a background pause finishes. While a recording is active it adds the players to `pausedPlayers` (no duplicates) and returns nothing; otherwise it returns them so the caller resumes them at once. Unit-tested with the existing mock script runner.
- `MiniRecorderView` (main actor) owns the timing: it calls `pauseForRecording()` right after `audioRecorder.startRecording()` and `resumeAfterRecording()` through one `endListening()` helper at every point where a recording ends (hotkey stop, cancel, Escape, the stop button, quit).
- `MiniRecorderWindowController` no longer pauses or resumes; it only forwards hotkey requests. `AppDelegate` keeps its resume on quit, which is harmless when nothing is paused.

Testing: the list handling is unit-tested. The end-to-end behaviour with real players needs Automation permission and a running player, so it is a manual check.
