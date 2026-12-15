# file-transcription Specification

## Purpose

Defines the Transcribe Audio screen: choosing or dropping an audio or video file, recording on the screen, and how results are shown and saved to history.

## Requirements

### Requirement: Choosing a file
The Transcribe Audio screen SHALL accept one audio or video file, chosen with "Upload Audio File", by clicking the drop zone, or by dropping it on "Drop audio or video file here". Of the dropped items, the first audio or video item SHALL be used. The screen SHALL ignore new files while it is transcribing or recording, or while the app is quitting.

#### Scenario: Dropping a video
- **WHEN** the user drops `meeting.mov` on the drop zone
- **THEN** the app copies it into the Recordings folder and transcribes the copy

#### Scenario: Dropping a text file
- **WHEN** the user drops a `.txt` file
- **THEN** nothing is transcribed

### Requirement: Chosen files are copied first
The chosen file SHALL be copied into `~/Library/Application Support/SpeakType/Recordings/`, creating the folder if needed, under the unique name `imported-<UUID>-<original file name>`, and the copy SHALL be transcribed. The original file SHALL NOT be modified, transcribed in place, or saved as a history recording. When a picked or dropped file cannot be copied, nothing SHALL be transcribed and the screen SHALL show "Couldn't import <file name>: <description>" as an error.

#### Scenario: Same name twice
- **WHEN** the user transcribes two different files both named `memo.m4a`
- **THEN** each history entry's recording is its own copy in the Recordings folder, and the first entry still plays the first file

#### Scenario: Dropped file that cannot be copied
- **WHEN** a dropped file cannot be copied
- **THEN** nothing is transcribed and the screen shows an error naming the file

### Requirement: Recording on the screen
"Start Recording" SHALL record from the microphone with the screen's own recorder, and the button SHALL read "Stop Recording" while recording. Stopping SHALL transcribe the recording. When the app starts quitting during a recording, the recording SHALL be stopped and transcribed before the app exits. Recording here SHALL NOT pause media.

#### Scenario: Record and stop
- **WHEN** the user clicks "Start Recording", speaks, and clicks "Stop Recording"
- **THEN** the recording is transcribed and the text is shown

### Requirement: Transcribing a file
Transcription SHALL use the selected model, or the loaded model when none is selected, loading it first if needed, and the language in `transcriptionLanguage`. While it runs the screen SHALL show "Transcribing...". On failure, including when no model is selected, the screen SHALL show the error's description as an error message, without "Copy" or "Paste", and nothing SHALL be saved.

#### Scenario: No model at all
- **WHEN** no model is selected or loaded and the user drops an audio file
- **THEN** the screen shows the error "Model not downloaded yet — download it from Settings → AI Models" with no Copy or Paste buttons

### Requirement: File transcription results
On success the screen SHALL show the cleaned transcript (see `transcription`) under "Transcription" with "Copy" and "Paste" buttons, and SHALL save a history entry with that text, the file's duration and the imported copy as its recording, with no model name or transcription time. "Paste" SHALL post ⌘V. When the cleaned transcript is empty, the screen SHALL show "No speech detected" as an error and nothing SHALL be saved.

#### Scenario: Saved to history
- **WHEN** a dropped file transcribes to "hello there"
- **THEN** the screen and History both show "hello there", and the entry's recording is the copy in the Recordings folder

#### Scenario: Silence
- **WHEN** a file transcribes to "[BLANK_AUDIO]"
- **THEN** the screen shows "No speech detected" and History is unchanged

### Requirement: Imported copies are kept
An imported copy SHALL be kept in the Recordings folder whether or not its transcription succeeds, and SHALL be removed only when the user deletes its history entry (see `history-storage`).

#### Scenario: Transcription fails
- **WHEN** an imported file fails to transcribe
- **THEN** its copy stays in the Recordings folder

### Requirement: Imported copy names and flags
A copy of a file Locked in Finder SHALL NOT be locked. When `imported-<UUID>-<original file name>` would exceed 255 bytes, the original base name SHALL be shortened to fit, keeping its extension.

#### Scenario: Locked file
- **WHEN** the user imports a file that is Locked in Finder and later deletes its history entry
- **THEN** the copy is deleted with the entry

#### Scenario: Very long name
- **WHEN** the user imports a file whose name is 240 characters long
- **THEN** the copy's name is shortened to 255 bytes, keeps its extension, and the file is transcribed

### Requirement: Busy while a dropped file is copied
While a dropped file is being copied, the screen SHALL show "Transcribing..." and SHALL ignore new files and "Start Recording".

#### Scenario: Second drop during a slow copy
- **WHEN** the user drops a large video and drops another file before the first has been copied
- **THEN** the second file is ignored and the first is transcribed
