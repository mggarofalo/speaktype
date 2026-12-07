# dictation-hotkey Specification

## Purpose

Defines the global key that starts and stops dictation: the 8 hotkey choices, hold and toggle modes, how the Fn key is kept from other apps, the custom chord, and how typing a shortcut while holding the hotkey cancels a recording. The recorder that responds to these events is in `dictation-session`.

## Requirements

### Requirement: Hotkey choices
The dictation hotkey SHALL be one of 8 options, stored as a raw string under the UserDefaults key `selectedHotkey`:

| Raw value | Shown as | Key code |
| --- | --- | --- |
| `fn` | Fn | 63 |
| `rightCommand` | Right ⌘ | 54 |
| `leftCommand` | Left ⌘ | 55 |
| `rightControl` | Right ⌃ | 62 |
| `leftControl` | Left ⌃ | 59 |
| `rightOption` | Right ⌥ | 61 |
| `leftOption` | Left ⌥ | 58 |
| `chord` | Custom Chord | none |

A missing or unrecognised `selectedHotkey` value SHALL mean `fn`.

#### Scenario: Nothing stored
- **WHEN** `selectedHotkey` has never been written
- **THEN** the Fn key starts dictation

#### Scenario: Unknown stored value
- **WHEN** `selectedHotkey` holds `"capsLock"`
- **THEN** the hotkey resolves to `fn`

### Requirement: Legacy Fn setting migration
When the legacy key `useFnKey` exists and is true, reading the hotkey SHALL write `fn` to `selectedHotkey`, remove `useFnKey`, and use Fn. A `useFnKey` of false SHALL be left in place and ignored.

#### Scenario: Upgrading from the Fn toggle
- **WHEN** `useFnKey` is true and the hotkey is read
- **THEN** `selectedHotkey` becomes `fn` and `useFnKey` no longer exists

### Requirement: Modifier hotkeys are detected from modifier changes
For the 7 modifier options, the app SHALL watch modifier-change events both globally and inside its own windows. An event SHALL count only when its key code matches the selected option. The key SHALL count as pressed when the option's modifier flag (function, command, control or option) is set on the event, and as released when it is not.

#### Scenario: Right Command chosen, left Command pressed
- **WHEN** the hotkey is Right ⌘ and the user presses left ⌘
- **THEN** no recording starts, because key code 55 does not match 54

### Requirement: The Fn key is swallowed
When the hotkey is Fn and the app could create its session event tap, the app SHALL intercept Fn modifier-change events with it, act on them, and stop them reaching other apps, so terminals do not receive stray escape sequences. Without the tap, Fn SHALL still work through the event monitors but SHALL reach other apps. If macOS disables the tap for timeout or user input, the app SHALL re-enable it.

#### Scenario: Pressing Fn in a terminal
- **WHEN** Fn is the hotkey and the user presses Fn while a terminal is focused
- **THEN** recording starts and the terminal receives no Fn event

### Requirement: Emoji picker suppression
On each Fn press the app SHALL post a synthetic F19 key down and key up (key code 80), so the macOS emoji picker does not open.

#### Scenario: Holding Fn
- **WHEN** Fn is the hotkey and the user presses it
- **THEN** the app posts F19 down and up, and the emoji picker does not open

### Requirement: Custom chord hotkey
When the hotkey is `chord`, the app SHALL use the shortcut the user recorded in Settings under the KeyboardShortcuts name `dictationChord`, which has no default. Pressing the chord SHALL count as pressing the hotkey and releasing it SHALL count as releasing it. The chord SHALL be registered with the system, and so consumed before the focused app sees it, only while `chord` is selected. Changing the hotkey selection in Settings SHALL enable or disable the registration immediately.

#### Scenario: Chord recorded but another hotkey selected
- **WHEN** the user recorded ⌃V but then selected Right ⌥
- **THEN** ⌃V reaches the focused app as normal

#### Scenario: Chord selected but never recorded
- **WHEN** `chord` is selected and no chord has been recorded
- **THEN** no key starts dictation

### Requirement: Hold and toggle recording modes
The recording mode SHALL be read from the integer UserDefaults key `recordingMode`: 0 (the default) is hold to record, and 1 is toggle. In hold mode, pressing the hotkey SHALL start recording and releasing it SHALL stop recording and start transcription. In toggle mode, each press SHALL send a stop request when the shared recorder is recording (including a recording started elsewhere in the app) and a start request otherwise, and releases SHALL do nothing.

#### Scenario: Hold mode
- **WHEN** `recordingMode` is 0 and the user holds Fn, speaks, and releases Fn
- **THEN** recording runs while Fn is held and transcription starts on release

#### Scenario: Toggle mode
- **WHEN** `recordingMode` is 1 and the user presses and releases Fn, speaks, then presses Fn again
- **THEN** the first press starts recording and the second press stops it

### Requirement: Duplicate hotkey events are ignored
A hotkey state change SHALL be ignored when it repeats the previous state change's pressed or released state less than 0.05 seconds after it. A press SHALL act only when the hotkey is not already held, and a release only when it is.

#### Scenario: Event tap and monitor both report Fn
- **WHEN** the event tap and the modifier monitor both report the same Fn press 10 ms apart
- **THEN** recording starts once

### Requirement: Pressing another key while holding the hotkey cancels
In hold mode with a modifier hotkey, a key press SHALL send a cancel request (see `dictation-session`) when all of these hold: the hotkey is held; the key press carries at least one modifier flag; its key code is not the hotkey's own; and it is not the synthetic F19 the app posted. Because the held hotkey's own flag is on every key press, any other key qualifies. The hotkey SHALL then count as released. This SHALL NOT apply in toggle mode or to the chord hotkey.

#### Scenario: Copying while holding Command
- **WHEN** the hotkey is Right ⌘ in hold mode and the user presses ⌘C while recording
- **THEN** the recording is cancelled and nothing is transcribed or saved

#### Scenario: Toggle mode is not cancelled
- **WHEN** `recordingMode` is 1 and the user presses ⌘C while recording
- **THEN** recording continues

#### Scenario: Plain letter while holding Option
- **WHEN** the hotkey is Right ⌥ in hold mode and the user types "a" while recording
- **THEN** the recording is cancelled

### Requirement: Quitting SpeakType does not cancel the recording
A ⌘Q key press SHALL NOT cancel the recording when SpeakType is the active app and Command is the only one of Command, Control, Option and Shift held. The quit then finishes the recording (see `app-shell`). A ⌘Q sent while another app is active, or a Q with other modifiers, SHALL still cancel the recording under the rule above.

#### Scenario: ⌘Q in SpeakType
- **WHEN** SpeakType is active, the user holds the Command hotkey and presses ⌘Q
- **THEN** the recording is not cancelled, and is transcribed and saved before the app quits

#### Scenario: ⌘Q in another app
- **WHEN** another app is active and the user presses ⌘Q while holding a Command hotkey
- **THEN** the recording is cancelled
