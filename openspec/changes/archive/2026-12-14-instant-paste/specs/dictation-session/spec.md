## MODIFIED Requirements

### Requirement: Successful transcription
When the transcript has text, the app SHALL first deliver the text (see `transcript-delivery`) unless the dictation was stopped with Escape, by quitting, or by a cancel request during transcription. It SHALL then save a history entry (see `history-storage`) with the transcript, the recording's duration, the recording file, the model's display name and the detected language, whether or not the text was delivered.

#### Scenario: Saved and delivered
- **WHEN** a dictation with Whisper Small transcribes to "hello world"
- **THEN** the text is delivered, and History shows "hello world" with "Whisper Small"

#### Scenario: Delivery does not wait for history
- **WHEN** a dictation transcribes to "hello world"
- **THEN** delivery starts before the recording's duration is read and before the history entry is queued

### Requirement: Flow log
Each step of the dictation flow SHALL append a line to `/tmp/speaktype_debug.log`, creating the file if needed. Each line SHALL carry the wall-clock time and the system uptime in seconds with millisecond precision, written as `[t=<seconds>.<3 digits>]`.

#### Scenario: Debugging a failed dictation
- **WHEN** a dictation fails
- **THEN** `/tmp/speaktype_debug.log` holds the steps up to the failure with their times

#### Scenario: Timing two steps
- **WHEN** "stopAndTranscribe called" is logged with `[t=1000.250]` and "Calling onCommit..." with `[t=1001.100]`
- **THEN** the time from releasing the hotkey to delivery reads as 0.85 seconds
