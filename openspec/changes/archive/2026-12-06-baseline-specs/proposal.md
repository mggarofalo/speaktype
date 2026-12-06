# Proposal

No Plane issue: this change sets up OpenSpec and records what the app already does.

## Why

SpeakType has no written specification. Its behaviour lives only in the code, the tests and a few AGENTS.md notes. Future changes need a baseline to write delta specs against, and the owner needs one place that says what each feature does today.

## What Changes

- Adds baseline specs for 16 capabilities. Every requirement is ADDED and describes current behaviour, checked against the code and unit tests on `main` at 15a18ad.
- Where the code looks wrong, the spec still states what it does. The suspected bugs are listed in the pull request rather than fixed.
- Out of scope:
  - Any change to application code, tests, stored data or settings.
  - Fixing the suspected bugs.
  - Code with no user-visible or caller-visible effect today: the unused models `AppSettings`, `HotkeyConfiguration`, `RecordingSession`, `TranscriptionResult` and `TranscriptionState`; `PermissionService`; the unused screens `PermissionsView`, `AudioInputView` and `HistoryDetailView`; `WhisperService.transcribeChunk`; `ClipboardService.appleScriptPaste`; the `toggleRecord` shortcut; the Dashboard's hidden file importer; the MLX engine case, which nothing can select.
  - Developer conveniences outside the release path: `make run-dev`, `make clean-dev`, `make uninstall`, `make dmg`, `make package`, the `logs-*` targets and `scripts/build-beta.sh`.

Stored data: untouched. No database, journal, recording, model file or UserDefaults key changes.

Engines: the specs cover both whisper.cpp and WhisperKit as they behave today. Neither changes.

## Capabilities

### New Capabilities

- `dictation-hotkey`: the hotkey choices, hold and toggle modes, Fn suppression, the custom chord, and cancel-by-shortcut.
- `dictation-session`: the recorder panel from start to finish: preconditions, status messages, the in-panel language and model menus, Escape and cancel.
- `transcript-delivery`: pasting into the app that was in front and restoring the clipboard, or clipboard-only delivery without Accessibility.
- `audio-capture`: the recording format and files, minimum length, level metering, microphone selection and permission.
- `transcription`: engine selection, model loading, readiness, decoding settings, custom vocabulary and transcript clean-up.
- `spoken-language`: the language list, per-model language memory, English-only models, the Settings picker and recent languages.
- `model-management`: the model catalog, where models live, how presence is judged, downloads, cancel and delete, and the AI Models screen.
- `history-storage`: the SQLite history, statistics records, search and paging, the recovery journal, single-writer locking, quitting, and the legacy import.
- `history-browser`: the History screen: paging, cards, search, copy, delete, clear all, playback and re-transcription.
- `usage-statistics`: the figures on the Dashboard, the Statistics screen and the menu bar.
- `file-transcription`: the Transcribe Audio screen.
- `media-pause`: pausing and resuming Music and Spotify around a dictation.
- `app-shell`: background running, the main window and sidebar, the menu bar item, Dock icon, launch at login, appearance, Settings layout and quitting.
- `onboarding`: the three first-run steps and their permission checks.
- `update-check`: tag-based update checks, skipping and reminders.
- `release-tooling`: `make release` and the whisper.cpp framework fetch script.

### Modified Capabilities

None. There are no existing specs.

## Impact

Adds `openspec/specs/` only. No code, build setting or dependency changes.
