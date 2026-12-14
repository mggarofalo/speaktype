## MODIFIED Requirements

### Requirement: English-only models always use English
A model that the catalog marks English-only SHALL be treated as English-only: the Whisper models whose variant ends in `.en`, and Parakeet TDT v2. Dictation with it SHALL always request "en", whatever language is stored. Language pickers SHALL be disabled for it and show "English". Settings SHALL explain "<model name> is English-only, so it ignores this setting. Choose a multilingual model to dictate in another language."

#### Scenario: Stored Spanish on an English-only model
- **WHEN** "es" is stored for Whisper Base (`openai_whisper-base.en`) and the user dictates
- **THEN** the transcription requests "en"

#### Scenario: Multilingual model on auto
- **WHEN** Whisper Tiny's stored language is "auto"
- **THEN** the transcription requests auto-detection

#### Scenario: Parakeet with a stored language
- **WHEN** "fr" is the fallback language and Parakeet TDT v2 is selected
- **THEN** the transcription requests "en" and the language picker shows "English"
