# Tasks

## 1. Refactor (behaviour unchanged)

- [ ] 1.1 Extract `MiniRecorderView.isEscapeActionable(...)` and use it in `handleEscape()`; unit tests for the predicate.

## 2. Consume Escape only during a dictation

- [ ] 2.1 The local key monitor consumes Escape only when `isEscapeActionable` is true and passes it on otherwise.

## 3. Manual check

- [ ] 3.1 On the owner's Mac: finish one dictation, then open History, type in search and press Escape; the search clears. Open Settings → Transcription → speech language popover and press Escape; it closes. Start a dictation, click into a SpeakType window and press Escape; the dictation stops without pasting.
