## REMOVED Requirements

### Requirement: Four-second segment files
**Reason**: Nothing reads the segment files; they doubled every recording's disk writes.
**Migration**: None needed. The app stops adding files to `~/Library/Application Support/SpeakType/Chunks/`. Files already there are left untouched and can be deleted by hand.

### Requirement: Segment files are kept
**Reason**: Segment files are no longer written.
**Migration**: None needed. Existing files in `Chunks/` stay until the owner deletes them.

## MODIFIED Requirements

### Requirement: Minimum recording length
A recording stopped to a finalised file (WhisperKit dictation, and the recorders on the Dashboard and Transcribe Audio screens) less than 0.5 seconds after it started SHALL wait until 0.5 seconds have passed before finalising the file. A whisper.cpp hotkey dictation SHALL NOT wait.

#### Scenario: A tap on the hotkey
- **WHEN** the engine is WhisperKit and the user presses and releases the hotkey within 0.1 seconds
- **THEN** about 0.5 seconds of audio is captured before the file is finalised

#### Scenario: A tap on the hotkey with whisper.cpp
- **WHEN** the engine is whisper.cpp and the user presses and releases the hotkey within 0.3 seconds
- **THEN** recording stops at once, with no padding

### Requirement: Finished files are checked
When a recording stops, its file SHALL count as usable only if the writer completed, the file exists, and it opens as an audio file. Otherwise the file SHALL be deleted. A recording stopped to a finalised file SHALL return no recording when its file is unusable. Stopping when nothing is recording SHALL return no recording.

#### Scenario: Zero-byte file
- **WHEN** a recording stopped to a finalised file leaves a 0-byte file
- **THEN** it is deleted and no transcription runs

### Requirement: Discarded recordings
A recording stopped with discard SHALL have its file deleted.

#### Scenario: Cancelled dictation
- **WHEN** a recording is cancelled
- **THEN** its recording file does not remain on disk

### Requirement: Microphone stays idle between recordings
The capture session SHALL run only while recording, apart from a pre-warm when the recorder panel is first created, and SHALL be stopped once each recording's file is finalised, unless another recording has started by then.

#### Scenario: After a dictation
- **WHEN** a recording has been stopped and finalised and no new recording has started
- **THEN** the macOS microphone indicator turns off

## ADDED Requirements

### Requirement: Audio is kept in memory while recording
While recording, the app SHALL also keep the audio in memory as 16,000 Hz, 1 channel, 32-bit float samples, converted from whatever format the microphone delivers. It SHALL keep every buffer delivered from the moment the capture session starts until the recording is stopped, including buffers that arrive before the recording file is ready. The audio captured so far SHALL be readable while the recording is still running. Each recording SHALL start with empty in-memory audio.

#### Scenario: A 48 kHz microphone
- **WHEN** the microphone delivers 2 seconds of 48,000 Hz audio
- **THEN** the in-memory audio holds about 32,000 samples

#### Scenario: Reading during a recording
- **WHEN** 3 seconds of a recording have been captured and it is still running
- **THEN** those 3 seconds can be read without stopping the recording

### Requirement: No fixed delay at the start of a recording
The app SHALL NOT wait a fixed time after the capture session has started before keeping audio.

#### Scenario: Speaking at once
- **WHEN** the user starts speaking as soon as the panel shows the meter
- **THEN** the audio from the first buffer the microphone delivers is in the in-memory audio
