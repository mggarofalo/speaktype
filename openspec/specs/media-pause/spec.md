# media-pause Specification

## Purpose

Defines the opt-in pausing of Music and Spotify while a dictation records, and resuming only the players SpeakType paused.

## Requirements

### Requirement: Pause media while dictating
When "Pause media while recording" (`pauseMediaDuringRecording`, off by default) is on, starting a dictation's recording, from the hotkey or the panel's button, SHALL pause Music (`com.apple.Music`) and Spotify (`com.spotify.client`) if they are running and their player state is "playing", ignoring case. A start request the recorder rejects SHALL NOT pause anything. It SHALL ask through AppleScript, never launching a player. With the setting off, nothing SHALL be paused.

#### Scenario: Spotify playing
- **WHEN** the setting is on, Spotify is playing, Music is not running, and the user starts a dictation
- **THEN** Spotify pauses and Music is not launched

#### Scenario: Setting off
- **WHEN** the setting is off and Spotify is playing
- **THEN** Spotify keeps playing during the dictation

#### Scenario: Rejected start
- **WHEN** the setting is on, Spotify is playing and the user presses the hotkey with no model selected
- **THEN** Spotify keeps playing

### Requirement: Paused-player list
The app SHALL add the players each pause stopped to its list of paused players, never replacing the list, so every player SpeakType paused is resumed. When a pause finishes after the recording it was for has already ended, the players it paused SHALL be resumed straight away.

#### Scenario: Second start request
- **WHEN** a start request paused Spotify and a second start request finds nothing playing
- **THEN** Spotify is still on the list and resumes when the dictation ends

#### Scenario: Very short hotkey hold
- **WHEN** the user holds the hotkey for less time than the pause takes, and the pause then stops Spotify
- **THEN** Spotify is resumed as soon as the pause finishes

### Requirement: Resume only what was paused
When a dictation's recording ends, however it ends (hotkey stop, hotkey cancel, the panel's stop button, Escape, or the app starting to quit), the app SHALL send "play" to each player it paused that is still running, and then forget the list, so a second resume does nothing. Resume SHALL happen when recording stops, before transcription finishes. A player the user had paused themselves SHALL NOT be resumed.

#### Scenario: Music was already paused
- **WHEN** Music was paused before the dictation and Spotify was playing
- **THEN** only Spotify resumes after the dictation

#### Scenario: Player quit during the dictation
- **WHEN** the paused Spotify is quit during the dictation
- **THEN** the app does not relaunch it

#### Scenario: Escape
- **WHEN** Spotify was paused for a dictation and the user presses Escape while recording
- **THEN** Spotify resumes

### Requirement: Script failures are ignored
An AppleScript error, including a denied Automation permission, SHALL count as "not playing" and SHALL NOT stop the dictation.

#### Scenario: Automation denied
- **WHEN** macOS denies SpeakType permission to control Spotify
- **THEN** the dictation runs and Spotify keeps playing
