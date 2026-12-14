## ADDED Requirements

### Requirement: Auto-detect identifies the language while recording
A dictation from the recorder panel that starts with the language "auto" on the whisper.cpp engine SHALL ask the engine for the spoken language once, as soon as 1.5 seconds of speech have been captured, using the audio captured up to that moment. If the first 30 seconds of audio hold under 1.5 seconds of speech, no detection SHALL run for that dictation.

#### Scenario: German dictation on auto-detect
- **WHEN** the language is "auto" and the user dictates ten seconds of German
- **THEN** the engine is asked for the language once during recording

#### Scenario: Two-word dictation
- **WHEN** the language is "auto" and the user dictates for one second
- **THEN** no detection runs during recording

### Requirement: Counting speech for detection
Speech SHALL be counted in 20 ms frames. A frame SHALL count when it is the third or later consecutive frame whose level is above −52 dBFS and more than 12 dB above the noise floor. The noise floor SHALL start at −50 dBFS, drop at once to any quieter frame's level (not below −80 dBFS), and otherwise rise by 0.02 dB per frame.

#### Scenario: Key click
- **WHEN** the only sound in a dictation is a 40 ms click
- **THEN** no speech is counted

### Requirement: Decoding with the detected language
When the hotkey is released and the language is still "auto", the dictation SHALL be decoded with the detected language if the engine gave it a probability of at least 0.5. A detection still running at that moment SHALL be waited for. Otherwise the dictation SHALL be decoded with auto-detect: when no detection ran, when its probability was below 0.5, when it failed, or when the model was not loaded at the time it was due.

#### Scenario: Detected German
- **WHEN** German was detected during recording with probability 0.97
- **THEN** the dictation is decoded as German without a second detection, and the history entry records "de"

#### Scenario: Doubtful guess
- **WHEN** the detection during recording answers Welsh with probability 0.3
- **THEN** the dictation is decoded with auto-detect

#### Scenario: Hotkey released while the detection runs
- **WHEN** the user releases the hotkey 0.2 seconds after the detection started
- **THEN** the dictation waits for that detection and is decoded with its language

### Requirement: Where detection while recording does not apply
A language chosen in the panel while recording SHALL be used as chosen, and the detection ignored. Dictations with a chosen language, English-only models, the WhisperKit engine, re-transcription from History, and the Transcribe Audio and Dashboard recorders SHALL NOT run this detection.

#### Scenario: Language picked during recording
- **WHEN** the dictation started on "auto" and the user picks French from the panel before releasing the hotkey
- **THEN** the dictation is decoded as French whatever was detected

#### Scenario: WhisperKit on auto-detect
- **WHEN** WhisperKit is the engine and the language is "auto"
- **THEN** no detection runs during recording
