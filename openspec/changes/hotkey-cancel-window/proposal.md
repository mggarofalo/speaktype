## Why

In hold mode with a modifier hotkey, any key pressed while the hotkey is held cancels the recording. The held hotkey's own flag is on every key press, so the "key press carries a modifier" check always passes. A user holding Right ⌥ who types "a" loses the whole dictation. Combo-cancel exists for one case: pressing a hotkey modifier as part of a shortcut such as ⌘C, which happens right after the modifier goes down.

## What Changes

- A key press with no modifier other than the hotkey's own cancels only within 0.5 s of the hotkey going down. After that, it is ignored and recording continues.
- A key press carrying a modifier other than the hotkey's own (Command, Control, Option or Shift) still cancels at any time.
- Toggle mode, the chord hotkey, the synthetic F19 and the ⌘Q-in-SpeakType rule are unchanged.

## Capabilities

### Modified Capabilities

- `dictation-hotkey`: the combo-cancel rule gains a 0.5 s window for keys without an extra modifier.

## Impact

- `speaktype/App/AppDelegate.swift`: moves the cancel decision into a pure static function, then records when the hotkey went down and times key presses against it.
- `speaktypeTests`: unit tests for the decision.
