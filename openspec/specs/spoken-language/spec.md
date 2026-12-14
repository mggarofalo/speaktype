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

### Requirement: Language picker in Settings
Settings → Transcription SHALL offer a "Speech language" picker that opens a popover with a "Search languages" field. With no search text it SHALL list "Current selection", then "Recent" when there are recent languages other than the current one, then "All languages". Choosing a language SHALL store it for the selected model and close the popover.

#### Scenario: Choosing French
- **WHEN** the user opens the picker and chooses French
- **THEN** the selected model's language becomes "fr" and the popover closes

### Requirement: Picker keyboard use
The picker's keyboard order SHALL be: the current language, the recent languages, "auto" if it is not current, then the rest. Up and Down SHALL move the highlight and stop at the ends, Return SHALL choose the highlighted language, and Escape SHALL close the popover unless the recorder panel's key monitor has already consumed it (see `dictation-session`). Typing SHALL clear the highlight.

#### Scenario: Down at the end
- **WHEN** the last language is highlighted and the user presses Down
- **THEN** the highlight stays on the last language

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
