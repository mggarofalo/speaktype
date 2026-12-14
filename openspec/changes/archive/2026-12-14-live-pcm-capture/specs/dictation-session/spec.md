## MODIFIED Requirements

### Requirement: Stop and transcribe
Stopping a recording SHALL transcribe it with the selected model and that model's effective language (see `spoken-language`). With the WhisperKit engine, stopping SHALL finalise the audio file and transcribe that file; when the finalised file is unusable, the panel SHALL close and nothing SHALL be transcribed or saved. With the whisper.cpp engine, see "whisper.cpp dictation transcribes from memory".

#### Scenario: Normal dictation
- **WHEN** the user records "hello world" and stops
- **THEN** the panel shows "Transcribing...", then the text is delivered and the panel closes

#### Scenario: Recording file unusable
- **WHEN** the engine is WhisperKit and the finished recording file is missing or cannot be opened
- **THEN** the panel closes and nothing is transcribed or saved

## ADDED Requirements

### Requirement: whisper.cpp dictation transcribes from memory
With the whisper.cpp engine, transcription SHALL start from the audio kept in memory (see `audio-capture`) without waiting for the recording file to be finalised or for the microphone to stop. Less than 0.1 seconds of audio SHALL be treated as an empty transcript. The history entry SHALL carry the recording file when it passes the file check, and no audio file otherwise.

#### Scenario: Recording file unusable with whisper.cpp
- **WHEN** the engine is whisper.cpp, the user dictates "hello", and the recording file fails the file check
- **THEN** "hello" is delivered and saved to History without an audio file

#### Scenario: A tap with whisper.cpp
- **WHEN** the engine is whisper.cpp and the recording holds 0.05 seconds of audio
- **THEN** the panel shows "No speech detected" and nothing is saved
