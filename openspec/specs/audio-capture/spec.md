# audio-capture Specification

## Purpose

Defines how SpeakType records the microphone: the WAV format and where files go, the minimum length, the audio kept in memory while recording, the input level used by the meter, microphone choice, and when the microphone is on.

## Requirements

### Requirement: Recording format and location
Each dictation SHALL be recorded to a new file named `recording-<Unix time in seconds, with fraction>.wav` in `~/Library/Application Support/SpeakType/Recordings/`, creating the folder if needed. The file SHALL be linear PCM, 16,000 Hz, 1 channel, 16-bit signed little-endian integers. Recording files SHALL be kept after transcription.

#### Scenario: A dictation's audio
- **WHEN** the user records a dictation at Unix time 1765000000.25
- **THEN** `Recordings/recording-1765000000.25.wav` exists afterwards as 16 kHz mono 16-bit PCM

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

### Requirement: Input level metering
While recording, each audio buffer SHALL produce a level between 0 and 1. The level SHALL be the RMS of every 4th sample converted to decibels, clamped to the range −50 dB to 0 dB, and scaled linearly so −50 dB is 0 and 0 dB is 1. A level below 0.01 SHALL be reported as 0. Float, 16-bit and 32-bit integer samples SHALL give the same level for the same signal. Levels SHALL reset to 0 when recording starts and stops.

#### Scenario: Half-scale level
- **WHEN** the input signal's RMS is −25 dB
- **THEN** the level is 0.5

#### Scenario: Near-silence is gated
- **WHEN** the input signal's RMS is −49.9 dB
- **THEN** the level is 0

### Requirement: Microphone selection
The input device list SHALL contain every connected microphone except devices whose name contains "Microsoft Teams", ignoring case. The chosen device SHALL be stored by its unique ID under the UserDefaults key `selectedAudioDeviceId` and restored at launch. When the stored device is not connected, or none is stored, the first device in the list SHALL be chosen and stored, so plugging the old device back in does not switch back to it. When no device remains, the stored ID SHALL be kept.

#### Scenario: Stored microphone unplugged
- **WHEN** the stored USB microphone is unplugged
- **THEN** the first remaining device becomes the selected device

#### Scenario: Only a Teams device
- **WHEN** no device was ever stored and the only input device is "Microsoft Teams Audio"
- **THEN** the list is empty and no device is selected

### Requirement: Device list updates
The device list SHALL refresh when a device is connected or disconnected, and a change of selected device SHALL rebuild the capture session for it, even during a recording, after which that recording receives no more audio. Settings → Audio SHALL list the devices by name, mark the selected one, show "No input devices found" when the list is empty, and offer "Refresh Devices".

#### Scenario: Plugging in a headset
- **WHEN** the user plugs in a USB headset while Settings → Audio is open
- **THEN** the headset appears in the list

### Requirement: Microphone stays idle between recordings
The capture session SHALL run only while recording, apart from a pre-warm when the recorder panel is first created, and SHALL be stopped once each recording's file is finalised, unless another recording has started by then.

#### Scenario: After a dictation
- **WHEN** a recording has been stopped and finalised and no new recording has started
- **THEN** the macOS microphone indicator turns off

### Requirement: Microphone permission request
Starting a recording SHALL ask macOS for microphone access when the permission has not been decided yet. A denied permission SHALL NOT stop the recording attempt.

#### Scenario: First recording on a fresh install
- **WHEN** the microphone permission has never been requested and the user starts a recording
- **THEN** macOS shows its microphone permission prompt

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
