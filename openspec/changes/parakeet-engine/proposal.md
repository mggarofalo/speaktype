## Why

Whisper large-v3-turbo on whisper.cpp takes about 0.55 s to transcribe a 4 s dictation and 3.5 s for a 90 s one. NVIDIA's Parakeet TDT 0.6B v2, run through the FluidAudio Swift package on CoreML, measured 44 ms and 214 ms on the same Mac and clips, with equal or better English word error rate (6.0% against 7.2% mean over ten real-speech sets). The owner dictates in English and agreed to an English-only Parakeet engine as an opt-in.

## What Changes

- Add a third transcription engine, "Parakeet", stored as `parakeet` in `transcriptionEngine`. whisper.cpp stays the default.
- Add one model that only this engine runs: Parakeet TDT v2 (`parakeet-tdt-0.6b-v2`), English-only, about 443 MB.
- Each engine gets its own model catalog. The Whisper engines keep the same five models; Parakeet lists its single model.
- Downloading the Parakeet model also compiles it for this Mac, behind the same progress row, so the 10–20 s CoreML compile never lands on a dictation.
- Switching engines keeps a valid model selected: the app remembers the model last used with each engine and restores it.
- Parakeet transcripts get the same clean-up as Whisper's. The custom vocabulary is not applied by Parakeet, and Settings says so.
- New dependency: FluidAudio, pinned to exactly 0.18.7.

## Out of scope

- Making Parakeet the default engine.
- Other FluidAudio models (Parakeet v3, Cohere Transcribe).
- Vocabulary boosting for Parakeet. FluidAudio's keyword rescoring rewrote ordinary words in testing and needs tuning first.
- Streaming or live partial text.
- Number formatting: Parakeet tends to spell numbers out ("seven million dollars"); no normalisation is added here.

## Stored data

- No existing UserDefaults key, file or stored format changes. `transcriptionEngine` gains the value `parakeet`; `selectedModelVariant` may hold `parakeet-tdt-0.6b-v2`. History rows already store the model variant as free text.
- New UserDefaults key `selectedModelVariantByEngine` (a JSON object from engine to model variant). It starts empty, so existing selections are untouched.
- New model files under `~/Library/Application Support/SpeakType/parakeet/`. whisper.cpp and WhisperKit model files are not moved or read differently.
- An older build that reads `transcriptionEngine = parakeet` falls back to whisper.cpp, as it does for any unknown value.

## Engines affected

Adds the Parakeet engine. whisper.cpp and WhisperKit behave as before, except that switching between engines now restores each engine's last-used model when the current one is not available.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `transcription`: third engine, its loading and decoding rules, engine control, vocabulary note, model selection across engine switches.
- `model-management`: per-engine catalog, Parakeet model files, presence, download-and-prepare, cancel and delete.
- `spoken-language`: English-only is a property of the model, not only of a `.en` variant name.

## Impact

- Code: `TranscriptionEngine.swift`, `AIModel.swift`, `ModelManager.swift`, `WhisperService.swift`, `LanguagePreferences.swift`, Settings and model-list views, plus new `ParakeetEngine`, `ParakeetModelStorage`, `ParakeetModelDownloadService`, `EngineModelSelection`.
- Dependencies: FluidAudio 0.18.7 (Apache-2.0), which brings a prebuilt `NemoTextProcessing` xcframework. The model weights are CC-BY-4.0 and downloaded from Hugging Face at the user's request.
- App size grows by the FluidAudio code; no model is bundled.
