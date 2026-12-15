# dictation-session Specification

## Purpose

Defines one dictation from hotkey press to finished text: the floating recorder panel, the checks made before recording, what the panel shows while recording and transcribing, the language and model menus inside it, and how Escape and cancel end a dictation. Recording files are in `audio-capture`, decoding in `transcription`, and pasting in `transcript-delivery`.

## Requirements

### Requirement: Recorder panel placement
Starting a dictation SHALL show a floating recorder panel 260 by 50 points, centred horizontally on the main screen's visible area and 50 points above its bottom edge. The panel SHALL appear on every Space and over full-screen apps, SHALL NOT take focus from the current app, and SHALL stay visible when SpeakType is not active.

#### Scenario: Dictating into another app
- **WHEN** the user presses the hotkey while a text editor is focused
- **THEN** the panel appears above the Dock and the text editor keeps focus

### Requirement: Panel while SpeakType is hidden
If SpeakType is hidden (⌘H) when the panel appears, the app SHALL unhide without activating and hide every other SpeakType window, so only the panel shows. No dictation SHALL start once the app has begun quitting.

#### Scenario: SpeakType hidden
- **WHEN** SpeakType was hidden with ⌘H and the user presses the hotkey
- **THEN** only the recorder panel appears, not the main window

### Requirement: Accessibility warning before recording
When Accessibility is not granted, starting a dictation SHALL show the alert "Accessibility Permission Required" with the buttons "Open Settings" and "Continue Anyway", and SHALL record anyway. "Open Settings" SHALL open the Accessibility privacy pane.

#### Scenario: Accessibility missing
- **WHEN** Accessibility is not granted and the user presses the hotkey
- **THEN** the alert appears and recording still starts

### Requirement: Model checks before recording
Before recording, the app SHALL check the model and SHALL NOT record when a check fails:

1. No model is selected (`selectedModelVariant` is empty): show "No model selected" for 2 seconds.
2. The WhisperKit model list is still being built: show "Checking downloaded models…", wait for it, then show "Ready — press the hotkey again" for 1 second.
3. The selected model is not downloaded for the active engine: show "Model not downloaded" for 2 seconds.

Each failed check SHALL then close the panel.

#### Scenario: No model selected
- **WHEN** `selectedModelVariant` is empty and the user presses the hotkey
- **THEN** the panel shows "No model selected" for 2 seconds and closes, and nothing is recorded

#### Scenario: Model deleted after selection
- **WHEN** the selected model's file has been removed from disk and the user presses the hotkey
- **THEN** the panel shows "Model not downloaded" and closes, and nothing is recorded

### Requirement: One dictation at a time
A start request SHALL be ignored while a recording or a transcription is already in progress. A stop request SHALL be ignored when nothing is recording or a transcription is already running. If no model is selected at stop time, the panel SHALL show "No AI model selected. Go to Settings → AI Models to download one." for 3 seconds and close.

#### Scenario: Hotkey pressed during transcription
- **WHEN** the panel shows "Transcribing..." and the user presses the hotkey
- **THEN** no new recording starts

### Requirement: Recording display
While recording, and while no model is loading, the panel SHALL show a red stop button, a level meter of 15 bars, the spoken-language menu, and a mode icon whose tooltip is "Hold to Record" or "Toggle to Record". Clicking the stop button SHALL stop recording and transcribe.

#### Scenario: Clicking stop
- **WHEN** the user clicks the stop button while recording in toggle mode
- **THEN** recording stops and transcription starts

### Requirement: Live level meter
The level meter SHALL take the latest input level every 0.06 seconds and scroll with the newest bar on the right. A level L between 0 and 1 SHALL give a bar 4 + 24 × √L points high. The meter SHALL reset to flat when recording ends.

#### Scenario: Silence
- **WHEN** the input level is 0
- **THEN** every bar is 4 points high

#### Scenario: Full level
- **WHEN** the input level is 1
- **THEN** the newest bar is 28 points high

### Requirement: Language menu in the panel
The panel's language menu SHALL offer "Auto-detect", up to 6 quick languages, a "More languages" submenu with every supported language, and "Clear recents" when there are recent languages. Choosing a language SHALL store it for the selected model (see `spoken-language`). The menu label SHALL read "Auto" for auto-detect, and the tooltip SHALL explain the current hint.

#### Scenario: Picking Spanish
- **WHEN** a multilingual model is selected and the user picks Spanish from the panel menu
- **THEN** that model's language becomes "es" and "es" is first in the recent list

### Requirement: Quick languages
The quick languages SHALL be, in order and without duplicates: the current model's language, the recent languages, then en, es, fr, de, hi, pt, ja and zh. "auto" and codes outside the supported list SHALL be skipped, and at most 6 SHALL be shown.

#### Scenario: No recents
- **WHEN** the model's language is "auto" and there are no recent languages
- **THEN** the quick languages are English, Spanish, French, German, Hindi and Portuguese

### Requirement: English-only models in the panel
For an English-only model, the panel's language menu SHALL be disabled and SHALL read "English".

#### Scenario: English-only model
- **WHEN** Whisper Small (English-only) is selected
- **THEN** the language menu is disabled and shows "English"

### Requirement: Switching model from the panel
Right-clicking the panel SHALL list every catalog model by name, with a checkmark on the selected one. Choosing a different model SHALL set `selectedModelVariant` and start loading it at once, showing "Warming up model..." until the load ends. A failed load SHALL leave the new selection in place.

#### Scenario: Switching to a downloaded model
- **WHEN** the user picks Whisper Base from the panel's context menu
- **THEN** `selectedModelVariant` becomes `openai_whisper-base.en` and the panel shows "Warming up model..." until it is loaded

### Requirement: Stop and transcribe
Stopping a recording SHALL transcribe it with the selected model and that model's effective language (see `spoken-language`). With the WhisperKit engine, stopping SHALL finalise the audio file and transcribe that file; when the finalised file is unusable, the panel SHALL close and nothing SHALL be transcribed or saved. With the whisper.cpp engine, see "whisper.cpp dictation transcribes from memory".

#### Scenario: Normal dictation
- **WHEN** the user records "hello world" and stops
- **THEN** the panel shows "Transcribing...", then the text is delivered and the panel closes

#### Scenario: Recording file unusable
- **WHEN** the engine is WhisperKit and the finished recording file is missing or cannot be opened
- **THEN** the panel closes and nothing is transcribed or saved

### Requirement: Loading the model on demand
When the selected model is not loaded for the active engine at transcription time, the app SHALL load it first, and the panel SHALL show "Warming up model..." while it loads. A failed load SHALL show the error text for 2 seconds and close the panel, saving nothing.

#### Scenario: Load fails
- **WHEN** the model cannot be loaded during a dictation
- **THEN** the panel shows the load error and closes, and no history entry is saved

### Requirement: Status while transcribing
During transcription the panel SHALL show "Transcribing...". When the model's language is auto-detect, it SHALL also show "Detected: <language>", using the language the engine reported for the most recent finished transcription in this session, which until the current one finishes is the previous dictation's.

#### Scenario: Auto-detect
- **WHEN** a dictation runs on auto-detect and the previous dictation was decoded as German
- **THEN** the panel shows "Detected: German" under "Transcribing..."

### Requirement: Empty or failed transcription
When the cleaned transcript is empty, the panel SHALL show "No speech detected" for 1.5 seconds and close, saving nothing. When transcription throws an error, the panel SHALL show "Transcription failed" for 2 seconds and close, saving nothing.

#### Scenario: Silence recorded
- **WHEN** the user records 3 seconds of silence
- **THEN** the panel shows "No speech detected", nothing is pasted, and no history entry is saved

### Requirement: Successful transcription
When the transcript has text, the app SHALL first deliver the text (see `transcript-delivery`) unless the dictation was stopped with Escape, by quitting, or by a cancel request during transcription. It SHALL then save a history entry (see `history-storage`) with the transcript, the recording's duration, the recording file, the model's display name and the detected language, whether or not the text was delivered.

#### Scenario: Saved and delivered
- **WHEN** a dictation with Whisper Small transcribes to "hello world"
- **THEN** the text is delivered, and History shows "hello world" with "Whisper Small"

#### Scenario: Delivery does not wait for history
- **WHEN** a dictation transcribes to "hello world"
- **THEN** delivery starts before the recording's duration is read and before the history entry is queued

### Requirement: Escape while recording
Pressing Escape while recording SHALL stop the recording, show "Stopping transcription...", transcribe it and save it to history, but SHALL NOT paste it or put it on the clipboard.

#### Scenario: Escape while recording
- **WHEN** the user presses Escape during a recording that contains speech
- **THEN** the transcript appears in History but is not pasted or put on the clipboard

### Requirement: Escape while transcribing
Pressing Escape while a transcription or model load runs SHALL show "Stopping transcription..." and close the panel after 0.8 seconds. The transcription SHALL carry on and be saved to history without being delivered.

#### Scenario: Escape during a long transcription
- **WHEN** the user presses Escape while the panel shows "Transcribing..."
- **THEN** the panel closes and the transcript later appears in History without being pasted

### Requirement: Escape key handling
Escape SHALL be detected both in other apps and in SpeakType's own windows. In SpeakType's own windows, the recorder's key monitor SHALL consume Escape only while a dictation is recording, transcribing, or loading its model; otherwise Escape SHALL reach the window as usual. Escape in other apps SHALL never be consumed.

#### Scenario: Escape in another app with no dictation
- **WHEN** no dictation is running and the user presses Escape in another app
- **THEN** SpeakType does nothing and the other app receives Escape

#### Scenario: Escape in History after a dictation
- **WHEN** a dictation has finished, the user types in History's search field and presses Escape
- **THEN** the search field is cleared

#### Scenario: Escape while a model loads from Settings
- **WHEN** no dictation is running, a model is loading because the user switched it in Settings, and the user presses Escape in a SpeakType window
- **THEN** the window receives Escape

#### Scenario: Escape in a SpeakType window during a dictation
- **WHEN** a dictation is recording and the user presses Escape in SpeakType's main window
- **THEN** the dictation stops as described in "Escape while recording" and the window does not receive Escape

### Requirement: Cancel discards the recording
A cancel request (see `dictation-hotkey`) during recording SHALL stop recording and delete the audio, with nothing transcribed or saved, and then close the panel. A cancel during a transcription SHALL let it finish and save to history, but SHALL stop the text being delivered. A cancel while quitting SHALL do nothing more. A cancel with nothing in progress SHALL just close the panel.

#### Scenario: Cancel during recording
- **WHEN** a cancel request arrives while recording
- **THEN** the audio file is deleted, no history entry is created, and the panel closes

#### Scenario: Cancel during transcription
- **WHEN** a cancel request arrives while the panel shows "Transcribing..."
- **THEN** the transcript is saved to History and is not pasted

### Requirement: Model warm-up when the panel is created
When the recorder panel is first created, the app SHALL start the audio capture session in advance and, if a model is selected, make sure it is loaded: reuse the model the launch load (see `transcription`) loaded, join that load while it runs, or start a new background load. A load failure at this point SHALL be logged only. While a model is loading, the panel SHALL show only "Warming up model...", hiding the stop button, meter and menus even if a recording is in progress.

#### Scenario: First dictation after launch
- **WHEN** the user presses the hotkey for the first time after launch with a downloaded model selected, after the launch load has ended
- **THEN** the panel does not show "Warming up model..." and transcription starts without a model load

#### Scenario: First dictation while the launch load is still running
- **WHEN** the user presses the hotkey while the launch load is still running
- **THEN** the panel shows "Warming up model..." and transcription waits for that load rather than starting a second one

#### Scenario: The launch load failed
- **WHEN** the model could not be loaded at launch and has since become loadable, and the user presses the hotkey for the first time
- **THEN** the model starts loading as the panel is created

### Requirement: Flow log
Each step of the dictation flow SHALL append a line to `/tmp/speaktype_debug.log`, creating the file if needed. Each line SHALL carry the wall-clock time and the system uptime in seconds with millisecond precision, written as `[t=<seconds>.<3 digits>]`.

#### Scenario: Debugging a failed dictation
- **WHEN** a dictation fails
- **THEN** `/tmp/speaktype_debug.log` holds the steps up to the failure with their times

#### Scenario: Timing two steps
- **WHEN** "stopAndTranscribe called" is logged with `[t=1000.250]` and "Calling onCommit..." with `[t=1001.100]`
- **THEN** the time from releasing the hotkey to delivery reads as 0.85 seconds

### Requirement: whisper.cpp dictation transcribes from memory
With the whisper.cpp engine, transcription SHALL start from the audio kept in memory (see `audio-capture`) without waiting for the recording file to be finalised or for the microphone to stop. Less than 0.1 seconds of audio SHALL be treated as an empty transcript. The history entry SHALL carry the recording file when it passes the file check, and no audio file otherwise.

#### Scenario: Recording file unusable with whisper.cpp
- **WHEN** the engine is whisper.cpp, the user dictates "hello", and the recording file fails the file check
- **THEN** "hello" is delivered and saved to History without an audio file

#### Scenario: A tap with whisper.cpp
- **WHEN** the engine is whisper.cpp and the recording holds 0.05 seconds of audio
- **THEN** the panel shows "No speech detected" and nothing is saved
