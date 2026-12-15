# spoken-language Specification

## Purpose

Defines the spoken-language hint: the supported languages, how each model remembers its own choice, why English-only models always use English, the Settings picker, recent languages, and how the detected language is shown.

## Requirements

### Requirement: Supported languages
The app SHALL offer a fixed list of 100 Whisper languages, each a code and a display name sorted by name, from `af` (Afrikaans) to `yo` (Yoruba), including `yue`, `haw`, `jw` and `nn`. "auto" SHALL mean auto-detect and SHALL be shown as "Auto-detect". A code not in the list SHALL be shown as the code itself.

#### Scenario: Unlisted code reported by the engine
- **WHEN** the engine reports the language "xx"
- **THEN** the app shows "xx"

### Requirement: Each model remembers its own language
The chosen language SHALL be stored per model in the UserDefaults key `transcriptionLanguageByModel`, a JSON object from model variant to language code. Choosing a language SHALL also write it to `transcriptionLanguage`, the fallback for models that have never had a language chosen. When `transcriptionLanguage` is unset, the fallback SHALL be "auto". Choosing a language with no model selected SHALL update only the fallback.

#### Scenario: Switching models and back
- **WHEN** the user picks Spanish on Whisper Medium, switches to Whisper Tiny and picks French, then switches back to Whisper Medium
- **THEN** Whisper Medium still uses Spanish

#### Scenario: A model never set
- **WHEN** the user last picked French on another model and selects Whisper Large v3 Turbo for the first time
- **THEN** Whisper Large v3 Turbo uses French

### Requirement: English-only models always use English
A model whose variant ends in `.en` SHALL be treated as English-only. Dictation with it SHALL always request "en", whatever language is stored. Language pickers SHALL be disabled for it and show "English". Settings SHALL explain "<model name> is English-only, so it ignores this setting. Choose a multilingual model to dictate in another language."

#### Scenario: Stored Spanish on an English-only model
- **WHEN** "es" is stored for Whisper Base (`openai_whisper-base.en`) and the user dictates
- **THEN** the transcription requests "en"

#### Scenario: Multilingual model on auto
- **WHEN** Whisper Tiny's stored language is "auto"
- **THEN** the transcription requests auto-detection

### Requirement: Language picker in Settings
Settings → Transcription SHALL offer a "Speech language" picker that opens a popover with a "Search languages" field. With no search text it SHALL list "Current selection", then "Recent" when there are recent languages other than the current one, then "All languages". Choosing a language SHALL store it for the selected model and close the popover.

#### Scenario: Choosing French
- **WHEN** the user opens the picker and chooses French
- **THEN** the selected model's language becomes "fr" and the popover closes

### Requirement: Picker keyboard use
The picker's keyboard order SHALL be: the current language, the recent languages, "auto" if it is not current, then the rest. Up and Down SHALL move the highlight and stop at the ends, Return SHALL choose the highlighted language, and Escape SHALL close the popover when no dictation is running (see `dictation-session`). Typing SHALL clear the highlight.

#### Scenario: Down at the end
- **WHEN** the last language is highlighted and the user presses Down
- **THEN** the highlight stays on the last language

#### Scenario: Escape closes the popover
- **WHEN** no dictation is running and the user presses Escape in the open popover
- **THEN** the popover closes

### Requirement: Picker search
Search SHALL trim spaces and match a language's code or name ignoring case and accents. It SHALL include "Auto-detect" when the text is part of "Auto-detect spoken language" or "auto". With no matches it SHALL show `No languages match "<text>"`.

#### Scenario: Search by code
- **WHEN** the user types " DE "
- **THEN** German appears in the results

#### Scenario: No match
- **WHEN** the user types "klingon"
- **THEN** the popover shows `No languages match "klingon"`

### Requirement: Recent languages
Choosing a language other than "auto", in Settings or in the recorder panel, SHALL move it to the front of the recent list in `recentTranscriptionLanguages` (comma-separated). The list SHALL hold at most 5 codes, without duplicates, and only codes from the supported list.

#### Scenario: Sixth language
- **WHEN** the recent list is "fr,de,es,it,pt" and the user picks Japanese
- **THEN** the recent list becomes "ja,fr,de,es,it"

### Requirement: Detected language is shown
Each dictation's history entry SHALL record the language the engine decoded it in. While a dictation on auto-detect is transcribing, the recorder panel SHALL show "Detected: <name>" for the language of the previous finished transcription, if any (see `dictation-session`).

#### Scenario: Auto-detect picks German
- **WHEN** a dictation on auto-detect is decoded as German
- **THEN** the history entry records "de"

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
