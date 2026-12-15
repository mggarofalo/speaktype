# Tasks

## 1. Media pause bookkeeping

- [x] 1.1 `MediaPlaybackService`: track whether a recording is active, add to the paused list instead of replacing it, and resume players whose pause finished after the recording ended (`recordPaused(_:)`). Unit tests for a late pause, a second empty pause, and normal resume.

## 2. Pause and resume with the recording

- [x] 2.1 `MiniRecorderView`: pause after a recording really starts and resume wherever it ends (hotkey stop, cancel, Escape, panel stop button, quit); remove pause and resume from `MiniRecorderWindowController`.

## 3. Manual check

- [ ] 3.1 On the owner's Mac, with "Pause media while recording" on and Spotify playing: tap the hold hotkey very briefly; Spotify resumes. Start a dictation and press Escape; Spotify resumes. Start and stop with the panel's button; Spotify pauses and resumes. With no model selected, press the hotkey; Spotify keeps playing.
