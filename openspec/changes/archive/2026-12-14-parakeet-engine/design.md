## Context

`WhisperService` (main actor) owns the observable load and transcribe state and routes to an engine by `TranscriptionEngineKind`. `ModelManager` forwards the model-picker UI to the selected engine's `ModelCatalogService`. Both currently branch on "whisper.cpp or else WhisperKit", and `AIModel.availableModels` is one list shared by both engines.

## Goals / Non-Goals

**Goals:** an opt-in Parakeet engine behind the existing seams; the CoreML compile paid at download time; no change for users who stay on Whisper.

**Non-Goals:** see the proposal's out-of-scope list.

## Decisions

- **Refactor first.** Before adding the engine, make the catalog and the routing explicit per engine: `AIModel.models(for:)`, `AIModel.isEnglishOnly` as a stored fact, and `switch` statements over `TranscriptionEngineKind` in `ModelManager` and `WhisperService`. Behaviour is unchanged and the existing tests stay green. This is why adding a case later is a compile-checked change, not a hunt for `== .whispercpp`.
- **`ParakeetEngine`** (an `actor`, not main-actor) owns the FluidAudio `AsrManager`. It loads from the app's own model folder and transcribes 16 kHz mono samples. It mirrors `WhisperCppEngine`, and `WhisperService` owns one instance. Clips shorter than FluidAudio's 0.3 s minimum are padded with silence so a one-word dictation is not rejected.
- **`ParakeetModelStorage`** (a caseless `enum`, nonisolated) knows the folder layout and the "prepared" marker. Presence means FluidAudio's own completeness check passes and the marker exists. The marker is written only after the model has been loaded once, which is what compiles it.
- **`ParakeetModelDownloadService`** (`ObservableObject`, main actor, a `ModelCatalogService`) downloads through FluidAudio (which compiles each part of the model as it arrives), then loads the model once through the same call the engine uses (`ParakeetModelStorage.loadModels`, FluidAudio's local-only `loadLocal`, which cannot fall back to a download), then writes the marker. FluidAudio restarts its progress fraction for each of the model's four parts, so a small `ProgressTracker` turns that into one forward-only bar. A download started after a cancel waits for the cancelled task, which may be inside an uninterruptible CoreML load. `ModelCatalogService` gains `downloadStage`, a per-variant label the row shows in place of "Downloading <variant>"; the Whisper services leave it empty.
- **`EngineModelSelection`** (a caseless `enum`) holds the pure rule for which model is selected after an engine switch, and reads and writes `selectedModelVariantByEngine`. Settings calls it from the existing `switchEngine()`.
- **Custom vocabulary is not applied.** FluidAudio's rescoring replaced ordinary words with listed terms in testing. Settings shows a one-line note instead of silently ignoring the list.
- **FluidAudio is pinned to exactly 0.18.7**, like WhisperKit's exact pin, because the package changes quickly.
- **`AIModel` keeps its Whisper-specific fields** (`ggmlFilename`, CoreML sizes). The Parakeet entry leaves `ggmlFilename` empty. Splitting engine-specific artefacts out of `AIModel` is not needed for one model.

## Risks / Trade-offs

- The CoreML compile cache belongs to the system. If macOS discards it (for example after an update), the next model load recompiles for 10–20 s. That load happens at launch or model selection and shows the normal loading state, not during a dictation unless the user dictates within those seconds.
- Parakeet returned empty text on about 3 of 636 test clips (short, noisy). The app shows its normal "No speech detected" path.
- The Parakeet engine decodes the WAV with `WhisperCppEngine.decodePCM`. Sharing that helper across engines is a small coupling, left in place to avoid colliding with the in-flight live-capture work.

## Testing

Unit tests cover the extracted logic: engine parsing, per-engine catalog, English-only resolution, selection across engine switches, storage presence and delete with a temporary folder, silence padding, and load-state routing through the existing loader seam. Downloading, compiling and real transcription need the network, CoreML and a microphone, so they are manual checks on the owner's Mac.
