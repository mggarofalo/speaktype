## MODIFIED Requirements

### Requirement: Engine selection
The transcription engine SHALL be read from the UserDefaults key `transcriptionEngine`: `whispercpp` for whisper.cpp (Metal), `whisperkit` for WhisperKit (CoreML) or `parakeet` for Parakeet (CoreML, through FluidAudio). The hidden value `mlx` SHALL use WhisperKit's models and pipeline. A missing or unrecognised value SHALL mean `whispercpp`. Each transcription and each model load SHALL use the engine selected when it started, even if the setting changes while it runs.

#### Scenario: Fresh install
- **WHEN** `transcriptionEngine` has never been set
- **THEN** dictations are transcribed by whisper.cpp

#### Scenario: Unknown value
- **WHEN** `transcriptionEngine` holds `"cloud"`
- **THEN** whisper.cpp is used

#### Scenario: Parakeet chosen
- **WHEN** `transcriptionEngine` holds `"parakeet"`
- **THEN** dictations are transcribed by the Parakeet engine

### Requirement: Engine control in Settings
Settings → Transcription SHALL offer a "whisper.cpp" / "WhisperKit" / "Parakeet" control, disabled while a switch or a model load is in progress, with the caption "whisper.cpp (Metal) is the default. Parakeet is faster and English-only. Each engine uses its own downloaded models." Choosing an engine SHALL store it, show "Checking downloaded models…" and refresh that engine's model list.

#### Scenario: Choosing WhisperKit
- **WHEN** the user picks "WhisperKit"
- **THEN** `transcriptionEngine` becomes `whisperkit` and the screen shows "Checking downloaded models…"

#### Scenario: Choosing Parakeet
- **WHEN** the user picks "Parakeet"
- **THEN** `transcriptionEngine` becomes `parakeet` and the screen shows "Checking downloaded models…"

### Requirement: Loading the model after an engine switch
After an engine switch, the app SHALL first choose the selected model for the new engine (see "Model selection after an engine switch"). If no model is then selected, Settings SHALL show "Choose a downloaded model for this engine in AI Models. Each engine keeps its own models." Otherwise it SHALL load the selected model and show "Ready to transcribe with this engine." on success or "Unable to load this model: <error>" on failure.

#### Scenario: Switching to WhisperKit without CoreML models
- **WHEN** the user picks WhisperKit and only whisper.cpp models are downloaded
- **THEN** the message tells them to choose a downloaded model in AI Models

#### Scenario: Switching to Parakeet before downloading its model
- **WHEN** the user picks Parakeet and the Parakeet model is not downloaded
- **THEN** no model is selected and the message tells them to choose a downloaded model in AI Models

### Requirement: A model must be on disk before it loads
Loading a model SHALL NOT download it. For whisper.cpp the model's `.bin` file SHALL pass the presence check in `model-management`; for WhisperKit the model's folder SHALL exist; for Parakeet the model SHALL pass the Parakeet presence check in `model-management`, and the load SHALL read only local files. Otherwise the load SHALL fail with "Model not downloaded yet — download it from Settings → AI Models", and any model already loaded SHALL stay usable.

#### Scenario: Missing WhisperKit folder
- **WHEN** WhisperKit is selected and the model's folder does not exist
- **THEN** loading fails with the "Model not downloaded yet" message

#### Scenario: Parakeet model not prepared
- **WHEN** Parakeet is selected and its model was downloaded but never prepared
- **THEN** loading fails with the "Model not downloaded yet" message

### Requirement: Custom vocabulary
Settings → Transcription SHALL offer a "Custom Vocabulary" text box stored in `customVocabulary`, empty by default. Its terms SHALL be split on commas and newlines, trimmed, and empty terms dropped. When any terms remain, the whisper.cpp and WhisperKit engines SHALL bias decoding with the prompt ` Glossary: <terms joined by ", ">.` (with a leading space). A change SHALL apply from the next transcription.

#### Scenario: Two terms
- **WHEN** `customVocabulary` is "SpeakType,\n Whisper "
- **THEN** the prompt is " Glossary: SpeakType, Whisper."

#### Scenario: Blank vocabulary
- **WHEN** `customVocabulary` holds only spaces and commas
- **THEN** no prompt is used

### Requirement: Transcript clean-up
Every transcript from any engine SHALL be cleaned before use. The clean-up SHALL remove `[BLANK_AUDIO]`, `[SILENCE]`, `<|nospeech|>` and `[S]` markers, then remove noise labels (below), then remove filler words when that setting is on, and finally collapse runs of whitespace to one space and trim both ends.

#### Scenario: Noise labels removed
- **WHEN** the raw text is "[Music] Hello (coughing) world [BLANK_AUDIO]"
- **THEN** the transcript is "Hello world"

## ADDED Requirements

### Requirement: Parakeet decoding
The Parakeet engine SHALL convert the audio to 16 kHz mono float samples and transcribe them with the loaded Parakeet model. Audio shorter than 0.3 seconds SHALL be padded with silence to 0.3 seconds before decoding. The language code "en" SHALL be reported with the text, whatever language was requested.

#### Scenario: English dictation
- **WHEN** Parakeet is selected and the audio is English speech
- **THEN** the English transcript is returned with language code "en"

#### Scenario: Very short clip
- **WHEN** the audio is 0.2 seconds long
- **THEN** it is decoded after padding instead of failing

### Requirement: Parakeet ignores the custom vocabulary
The Parakeet engine SHALL NOT use the custom vocabulary. While Parakeet is selected, the "Custom Vocabulary" section SHALL show "Parakeet does not use the custom vocabulary. Switch to whisper.cpp or WhisperKit to apply it."

#### Scenario: Vocabulary with Parakeet
- **WHEN** `customVocabulary` is "SpeakType" and Parakeet is selected
- **THEN** the dictation is transcribed without the vocabulary and Settings shows the Parakeet note

### Requirement: Model selection is remembered per engine
The app SHALL remember the model last selected with each engine in the UserDefaults key `selectedModelVariantByEngine`, a JSON object from engine value to model variant, empty by default. When the engine is switched, the outgoing engine's selection SHALL be recorded under that engine.

#### Scenario: Leaving whisper.cpp
- **WHEN** Whisper Small is selected under whisper.cpp and the user switches to Parakeet
- **THEN** `selectedModelVariantByEngine` holds `openai_whisper-small.en` for `whispercpp`

### Requirement: Model selection after an engine switch
After an engine switch, the selected model SHALL be the first of these that is in the new engine's catalog and downloaded for it: the current selection, then the model remembered for the new engine, then the first downloaded model in the new engine's catalog order. When none qualifies the selection SHALL be cleared.

#### Scenario: Switching to Parakeet and back
- **WHEN** Whisper Small is selected under whisper.cpp, the user switches to Parakeet with its model downloaded, and then switches back to whisper.cpp
- **THEN** Parakeet TDT v2 is selected while Parakeet is the engine, and Whisper Small is selected again afterwards

#### Scenario: Shared Whisper model
- **WHEN** Whisper Tiny is selected under whisper.cpp, is also downloaded for WhisperKit, and the user switches to WhisperKit
- **THEN** Whisper Tiny stays selected
