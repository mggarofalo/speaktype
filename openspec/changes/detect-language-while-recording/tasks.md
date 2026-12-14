# Tasks

## 1. Language detection in the engine

- [x] 1.1 Add `WhisperCPPContext.detectLanguage(samples:threads:)` over `whisper_lang_auto_detect`, returning the language and its probability. Verify with a probe on English, German, Spanish, French and Japanese clips that it names the language and that a decode given that language matches the auto-detect decode.
- [x] 1.2 Add `detectLanguage(samples:)` to `WhisperCppEngine` and `WhisperService`; the service returns nil for another engine or an unloaded model. Verify the app target builds.

## 2. Detection policy

- [x] 2.1 Add `SpeechMeter`, `LanguageDetectionPolicy` and `LiveLanguageDetector` in `LiveLanguageDetection.swift`, with unit tests for the speech count, the 1.5 s threshold, the 0.5 probability floor, the 30 s give-up, the failed detection and waiting for a detection in flight. Verify the tests pass.

## 3. Use it in a dictation

- [ ] 3.1 In `MiniRecorderView`, create a `LiveLanguageDetector` when a dictation starts on "auto" with whisper.cpp, feed it the live samples, and at stop decode with its language when the setting is still "auto". Verify the app and test targets build.

## 4. Manual check on the owner's Mac

- [ ] 4.1 Run `make test-unit`. Verify it passes.
- [ ] 4.2 With "Auto-detect" and Whisper Large v3 Turbo, dictate a sentence of five seconds or more. Verify `make logs` shows one "Detected language" line during recording, the "Transcribed" line reports the same language, and the text pastes as before.
- [ ] 4.3 Dictate two words (under 1.5 s). Verify no "Detected language" line appears and the text is correct.
- [ ] 4.4 Dictate a sentence in a second language, if one is to hand. Verify the history entry shows that language.
