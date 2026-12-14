# Design

## Context

`whisper_full` with no language runs `whisper_lang_auto_detect` on the clip and then transcribes. The detection is one encoder pass plus one decoder step, about 0.5 s on large-v3-turbo on an M4 Pro whatever the clip length. Benchmarks on nine English clips showed that giving the decode a language detected during recording produced the same transcript as auto-detect in every run. A probe on German, Spanish, French, Japanese and English clips named the right language from the first 1.5 s of audio with probability 0.87 to 1.00, and the decode given that language matched the auto-detect decode.

The stacked-on change captures each dictation as 16 kHz mono samples in memory and lets the engine transcribe samples directly. This change consumes that stream.

## Goals / Non-Goals

**Goals:**

- Remove the language-detection pass from the wait after the hotkey is released, for dictations on "Auto-detect".
- Never produce a transcript in a language the plain auto-detect decode would not have chosen on confident audio; when in doubt, behave exactly as before.

**Non-Goals:**

- Faster decoding of the speech itself.
- Remembering the language between dictations.
- Detection for the WhisperKit engine.

## Decisions

**One detection per dictation, at 1.5 s of speech.** Shorter prefixes were less certain in the probe (0.59 at 0.5 s on one clip). A second attempt on low confidence was considered and left out: no test clip needed one, and the fallback already covers it.

**A probability floor of 0.5.** `whisper_full` takes the top language however weak. Pinning only a confident guess means a doubtful prefix is re-judged by the decode on the whole clip. The value is a judgement, not a measurement; no test clip came near it.

**Speech is measured with an energy gate, not a voice-activity model.** `SpeechMeter` counts 20 ms frames that are the third or later consecutive frame louder than both −52 dBFS and 12 dB above a noise floor that drops to the quietest audio heard and creeps up 1 dB a second. It only needs to avoid running the detection on silence. Silero through whisper.cpp was the alternative; it needs a model file the app does not ship.

**Give up after 30 s of audio without 1.5 s of speech.** whisper.cpp's own detection reads only the first 30 s, and this bounds the detector's copy of the audio at about 2 MB.

**At stop, wait for a detection still in flight.** `WhisperCppEngine` is an actor, so the decode would queue behind the detection anyway. Using its answer costs nothing more and saves the decode its own pass.

**The language setting is read again at stop.** If the user picked a language from the panel while recording, that choice wins and the detection is ignored.

## Ownership

| Piece | Type | Isolation |
| --- | --- | --- |
| Call into whisper.cpp | `WhisperCPPContext.detectLanguage` | caller's (the engine actor) |
| Engine entry point | `WhisperCppEngine.detectLanguage(samples:)` | the actor, serialized with `transcribe` |
| Engine routing; nil for other engines or an unloaded model | `WhisperService.detectLanguage(samples:)` | main actor |
| When to detect, whether to pin | `LanguageDetectionPolicy` (struct) | none; pure |
| Speech measurement | `SpeechMeter` (struct) | none; pure |
| One dictation's detection | `LiveLanguageDetector` (class, lock-protected) | none; fed from the capture queue, finished from the main actor |
| Creating the detector and using its answer | `MiniRecorderView` | main actor |

## Risks / Trade-offs

- **A dictation that switches language after its first seconds** is decoded in the first language. Auto-detect has the same limit (it reads the start of the clip), but its window is 30 s where this one is the first 1.5 s of speech.
- **A confident wrong guess on a short prefix** would pin the wrong language. Not seen in testing; the probability floor is the guard. All test audio was clean read or synthetic speech.
- **The GPU does about 0.5 s of work during recording.** The level meter and capture run on other queues and are not affected.

## Testing

- `SpeechMeter`, `LanguageDetectionPolicy` and `LiveLanguageDetector` are covered by unit tests with synthetic audio and a stub engine.
- The whisper.cpp call and the end-to-end wait need a loaded model and a microphone, so they are a manual check on the owner's Mac.
