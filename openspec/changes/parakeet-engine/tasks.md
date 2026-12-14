## 1. Refactor (behaviour unchanged)

- [ ] 1.1 Give each engine its own model catalog: `AIModel.whisperModels`, `AIModel.models(for:)`, `AIModel.allModels`; replace `availableModels`; make `isEnglishOnly` a stored property. Existing tests stay green.
- [ ] 1.2 Route by `switch` over `TranscriptionEngineKind` in `ModelManager` and `WhisperService` instead of "whisper.cpp or else".

## 2. Parakeet engine

- [ ] 2.1 Add the FluidAudio 0.18.7 package to the app target.
- [ ] 2.2 Add `TranscriptionEngineKind.parakeet` and the Parakeet TDT v2 catalog entry, with tests for engine parsing, catalogs and English-only resolution.
- [ ] 2.3 Add `ParakeetModelStorage` (folder, presence with prepared marker, delete) with tests against a temporary folder.
- [ ] 2.4 Add `ParakeetModelDownloadService` (download, prepare, cancel, delete) and `downloadStage` on `ModelCatalogService`; show the stage in the model row.
- [ ] 2.5 Add `ParakeetEngine` (load, transcribe, silence padding) with a test for padding; route load and transcribe in `WhisperService` with a load-state test.
- [ ] 2.6 Add `EngineModelSelection` and use it when the engine is switched, with tests for the selection rule.
- [ ] 2.7 Settings: third engine option, updated caption, vocabulary note.

## 3. Verification

- [ ] 3.1 `xcodebuild build-for-testing` compiles the app and the unit tests.
- [ ] 3.2 Manual check on the owner's Mac: `make test-unit`.
- [ ] 3.3 Manual check on the owner's Mac: pick Parakeet in Settings → Transcription, download the model in AI Models, watch the row go from a percentage to "Preparing model for this Mac…" to "Use"/"Selected"; dictate a short and a long sentence; quit and relaunch and dictate again without a long wait; switch back to whisper.cpp and confirm the previous Whisper model is selected and dictation works; delete the Parakeet model.
