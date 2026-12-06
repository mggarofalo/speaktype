# media-pause Specification

## Purpose

Defines the opt-in pausing of Music and Spotify while a dictation records, and resuming only the players SpeakType paused.

## Requirements

### Requirement: Pause media while dictating
When "Pause media while recording" (`pauseMediaDuringRecording`, off by default) is on, every hotkey start request, even one the recorder then rejects, SHALL pause Music (`com.apple.Music`) and Spotify (`com.spotify.client`) if they are running and their player state is "playing", ignoring case. The app SHALL ask through AppleScript and SHALL never launch a player that is not running. When the setting is off, nothing SHALL be paused.

#### Scenario: Spotify playing
- **WHEN** the setting is on, Spotify is playing, Music is not running, and the user starts a dictation
- **THEN** Spotify pauses and Music is not launched

#### Scenario: Setting off
- **WHEN** the setting is off and Spotify is playing
- **THEN** Spotify keeps playing during the dictation

### Requirement: Paused-player list
It SHALL replace its list of paused players with the ones it paused this time. The panel's own stop button does not pause or resume media.

#### Scenario: Second start request
- **WHEN** a start request paused Spotify and a second start request finds nothing playing
- **THEN** the paused list is empty and Spotify is not resumed later

### Requirement: Resume only what was paused
When the hotkey stops or cancels the recording, or the app starts quitting, the app SHALL send "play" to each player it paused that is still running, and then forget the list, so a second resume does nothing. Resume SHALL happen when recording stops, before transcription finishes. Stopping with Escape or the panel's stop button SHALL NOT resume media. A player the user had paused themselves SHALL NOT be resumed.

#### Scenario: Music was already paused
- **WHEN** Music was paused before the dictation and Spotify was playing
- **THEN** only Spotify resumes after the dictation

#### Scenario: Player quit during the dictation
- **WHEN** the paused Spotify is quit during the dictation
- **THEN** the app does not relaunch it

### Requirement: Script failures are ignored
An AppleScript error, including a denied Automation permission, SHALL count as "not playing" and SHALL NOT stop the dictation.

#### Scenario: Automation denied
- **WHEN** macOS denies SpeakType permission to control Spotify
- **THEN** the dictation runs and Spotify keeps playing
