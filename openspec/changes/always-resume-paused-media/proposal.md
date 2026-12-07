# Proposal

## Why

With "Pause media while recording" on, Music or Spotify can be left paused after a dictation:

- Every hotkey start request pauses media, even one the recorder then rejects (no model, model not downloaded, model list still loading, already transcribing).
- The pause runs off the main thread and then *replaces* the paused-player list. A second start request that finds nothing playing overwrites the list with nothing, so the player paused by the first is never resumed.
- A hotkey hold shorter than the AppleScript round-trip resumes before the list is set, so the player stays paused.
- Stopping with Escape or the panel's stop button never resumes, and the panel's own start button never pauses.

## What Changes

- Media is paused when a dictation's recording actually starts, after the recorder's checks, however it was started (hotkey or the panel's button). A rejected start pauses nothing.
- Media is resumed whenever a dictation's recording ends, however it ends: hotkey stop, hotkey cancel, the panel's stop button, Escape, or quitting.
- The paused-player list is added to rather than replaced. If the pause finishes after the recording has already ended, the players it paused are resumed straight away.
- Out of scope: which players are supported (Music and Spotify), and the Transcribe Audio screen, which still does not pause media.

Stored data: none. The `pauseMediaDuringRecording` setting is unchanged.

Engines: neither.

## Capabilities

### Modified Capabilities

- `media-pause`: when media is paused and resumed, and how the paused-player list is kept.
