## MODIFIED Requirements

### Requirement: whisper.cpp decoding
The whisper.cpp engine SHALL use the GPU, greedy sampling, and `max(1, active processor count − 2)` threads, on 16 kHz mono float samples. For "auto" it SHALL pass the language detected while recording when there is one (see `spoken-language`), and otherwise pass no language. It SHALL never set whisper.cpp's detect-language-only flag. The language code used SHALL be reported with the text.

#### Scenario: Auto-detect transcribes
- **WHEN** the language is "auto", no language was detected while recording, and the audio is French speech
- **THEN** the French transcript is returned with language code "fr"

#### Scenario: Language detected while recording
- **WHEN** the language is "auto" and French was detected while recording
- **THEN** the decode is given "fr" and the French transcript is returned with language code "fr"
