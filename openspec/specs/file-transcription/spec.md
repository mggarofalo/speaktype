# file-transcription Specification

## Purpose

Defines the Transcribe Audio screen: choosing or dropping an audio or video file, recording on the screen, and how results are shown and saved to history.

## Requirements

### Requirement: Choosing a file
The Transcribe Audio screen SHALL accept one audio or video file, chosen with "Upload Audio File", by clicking the drop zone, or by dropping it on "Drop audio or video file here". Of the dropped items, the first audio or video item SHALL be used. The screen SHALL ignore new files while it is transcribing or recording, or while the app is quitting.

#### Scenario: Dropping a video
- **WHEN** the user drops `meeting.mov` on the drop zone
- **THEN** the app copies it to the temporary folder as `meeting.mov` and transcribes it

#### Scenario: Dropping a text file
- **WHEN** the user drops a `.txt` file
- **THEN** nothing is transcribed

### Requirement: Chosen files are copied first
The chosen file SHALL be copied to the system temporary folder under its original name, replacing any file of that name, and the copy SHALL be transcribed. When a picked file cannot be copied, the original SHALL be transcribed instead. When a dropped file cannot be copied, nothing SHALL be transcribed and no message SHALL be shown.

#### Scenario: Same name twice
- **WHEN** the user transcribes two different files both named `memo.m4a`
- **THEN** the second copy replaces the first in the temporary folder

### Requirement: Recording on the screen
"Start Recording" SHALL record from the microphone with the screen's own recorder, and the button SHALL read "Stop Recording" while recording. Stopping SHALL transcribe the recording. When the app starts quitting during a recording, the recording SHALL be stopped and transcribed before the app exits. Recording here SHALL NOT pause media.

#### Scenario: Record and stop
- **WHEN** the user clicks "Start Recording", speaks, and clicks "Stop Recording"
- **THEN** the recording is transcribed and the text is shown

### Requirement: Transcribing a file
Transcription SHALL use the selected model, or the loaded model when none is selected, loading it first if needed, and the language in `transcriptionLanguage`. While it runs the screen SHALL show "Transcribing...". On failure, including when no model is selected, the result area SHALL show "Error: <description>" and nothing SHALL be saved.

#### Scenario: No model at all
- **WHEN** no model is selected or loaded and the user drops an audio file
- **THEN** the screen shows "Error: Model not downloaded yet — download it from Settings → AI Models"

### Requirement: File transcription results
On success the screen SHALL show the engine's text under "Transcription" with "Copy" and "Paste" buttons, and SHALL save a history entry with the cleaned text with the transcript, the file's duration and the file it transcribed, with no model name or transcription time. "Paste" SHALL post ⌘V. An error message shown in the result area SHALL get the same buttons.

#### Scenario: Saved to history
- **WHEN** a dropped file transcribes to "hello there"
- **THEN** History holds an entry "hello there" whose recording is the temporary copy
