# transcription Specification

## Purpose

Defines how audio becomes text: choosing between the whisper.cpp, WhisperKit and Parakeet engines, loading models, the whisper.cpp decoding settings, the custom vocabulary prompt, and the clean-up applied to every transcript. Which models exist and where they live is in `model-management`; the spoken language is in `spoken-language`.

## Requirements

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

### Requirement: One model load at a time
A load request for the same engine and model as a load already running SHALL wait for that load and share its result. A request for a different engine or model while a load runs SHALL fail at once with "Model loading already in progress". Cancelling one waiter SHALL NOT cancel the shared load. A failed load SHALL be reported to every waiter, and a later request SHALL start a new load.

#### Scenario: Warm-up and dictation race
- **WHEN** the panel's warm-up is loading Whisper Small and the user's first dictation asks for Whisper Small
- **THEN** the dictation waits for the same load instead of starting another

#### Scenario: Conflicting request
- **WHEN** Whisper Small is loading and Whisper Base is requested
- **THEN** the second request fails with "Model loading already in progress"

### Requirement: Ready means the selected engine and model are loaded
A model SHALL count as ready only when it is the active model for the currently selected engine. A model loaded earlier for the other engine SHALL NOT count. Switching back to an engine whose model is still in memory SHALL reuse it without reloading. Transcribing when the active model does not belong to the selected engine SHALL fail with "Model is not initialized".

#### Scenario: Engine switched after loading
- **WHEN** Whisper Small was loaded under whisper.cpp and the engine is switched to WhisperKit
- **THEN** Whisper Small is not ready until it is loaded for WhisperKit

### Requirement: whisper.cpp decoding
The whisper.cpp engine SHALL use the GPU, greedy sampling, and `max(1, active processor count − 2)` threads. It SHALL convert the audio to 16 kHz mono float samples. It SHALL request auto-detection by passing no language, and SHALL never set whisper.cpp's detect-language-only flag. The detected or requested language code SHALL be reported with the text.

#### Scenario: Auto-detect transcribes
- **WHEN** the language is "auto" and the audio is French speech
- **THEN** the French transcript is returned with language code "fr"

### Requirement: whisper.cpp decoding settings
Settings → Transcription SHALL show a "Decoding" section only while `transcriptionEngine` is exactly `whispercpp`, with these controls:

| Control | UserDefaults key | Range and step | Default |
| --- | --- | --- | --- |
| Entropy threshold | `whisperCppEntropyThreshold` | 0.5 to 6.0, step 0.1 | 3.0 |
| Temperature increment | `whisperCppTemperatureIncrement` | 0.0 to 1.0, step 0.05 | 0.2 |
| Carry context between dictations | `whisperCppCarryContext` | on or off | off |

#### Scenario: WhisperKit selected
- **WHEN** WhisperKit is the engine
- **THEN** the "Decoding" section is hidden

### Requirement: Decoding values are clamped
A stored entropy threshold of 0 or less SHALL be treated as 3.0, and other values SHALL be clamped to 0.5 to 6.0. The temperature increment SHALL be clamped to 0.0 to 1.0, and 0 SHALL be honoured.

#### Scenario: Out-of-range threshold
- **WHEN** `whisperCppEntropyThreshold` is set to 10 with `defaults write`
- **THEN** whisper.cpp decodes with an entropy threshold of 6.0

#### Scenario: Zero temperature increment
- **WHEN** `whisperCppTemperatureIncrement` is 0
- **THEN** whisper.cpp decodes with a temperature increment of 0

### Requirement: Context between dictations
With "Carry context between dictations" off, each dictation SHALL be decoded without the previous dictation's text as context. With it on, whisper.cpp's default carry-over SHALL apply.

#### Scenario: Context off
- **WHEN** "Carry context" is off and the user dictates two different sentences in a row
- **THEN** the first sentence's text is not used as context for the second

### Requirement: Resetting decoding settings
A "Reset to validated defaults" button SHALL appear only when a decoding value differs from its default, and SHALL restore all 3 defaults.

#### Scenario: After changing the threshold
- **WHEN** the entropy threshold is 4.0 and the user clicks "Reset to validated defaults"
- **THEN** the threshold is 3.0, the increment is 0.2, carry context is off, and the button disappears

### Requirement: WhisperKit decoding
The WhisperKit engine SHALL load the model with the audio encoder and text decoder on CPU and GPU, not the Neural Engine, unless the UserDefaults key `debugComputeUnits` is `cpuAndNeuralEngine`, `all` or `cpuOnly`. It SHALL transcribe with voice-activity chunking, pass no language for "auto", and join the segments' text with spaces. When a vocabulary prompt is used, the first-token log-probability threshold SHALL be turned off.

#### Scenario: Default compute units
- **WHEN** `debugComputeUnits` is unset
- **THEN** WhisperKit models load on CPU and GPU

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

### Requirement: Noise labels
A noise label in square brackets or parentheses SHALL be removed, ignoring case and spaces inside the brackets, for these terms: applause, background noise, blank audio, breathing, cough, coughing, exhale, heartbeat, indistinct, inaudible, inhale, laughing, laughter, loud noise, muffled speech, music, noise, silence, sigh, sighs, sniffing, static, unclear speech, unintelligible, wind, wind blowing, wind noise.

#### Scenario: Unknown label kept
- **WHEN** the raw text is "Hello [door slams]"
- **THEN** the transcript is "Hello [door slams]"

### Requirement: Filler words
When "Remove filler words" (`removeFillerWords`, off by default) is on, clean-up SHALL remove whole words matching um, uh, erm, hmm or mhm, with their last letter repeated any number of times (for example "ummm"), ignoring case, together with one following comma or full stop. It SHALL then remove spaces before commas and full stops.

#### Scenario: Fillers removed
- **WHEN** "Remove filler words" is on and the raw text is "Um, I think, uh, we should go"
- **THEN** the transcript is "I think, we should go"

#### Scenario: Words containing fillers kept
- **WHEN** "Remove filler words" is on and the raw text is "the umbrella is ahead"
- **THEN** the transcript is unchanged

#### Scenario: Fillers kept when off
- **WHEN** "Remove filler words" is off and the raw text is "um hello"
- **THEN** the transcript is "um hello"

### Requirement: Free the model before quitting
Before the app exits, the whisper.cpp model SHALL be released, so ggml's Metal teardown does not abort the process.

#### Scenario: Quit after dictating
- **WHEN** the user dictates once with whisper.cpp and then presses ⌘Q
- **THEN** the app exits without a crash report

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
