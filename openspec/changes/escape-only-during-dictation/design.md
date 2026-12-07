# Design

- `MiniRecorderView` (main actor) gets `static func isEscapeActionable(isListening:isProcessing:isWarmingUp:isModelLoading:) -> Bool`, the one statement of when Escape acts on a dictation. `handleEscape()` guards on it, and the local key monitor returns `nil` (consumes the event) only when it is true, otherwise it returns the event unchanged.
- The monitor reads the view's current state synchronously on the main thread, where AppKit delivers local monitor events.

Testing: the predicate is unit-tested. Whether Escape reaches History's search field and the language popover is a manual check, since UI tests can't drive the app here.
