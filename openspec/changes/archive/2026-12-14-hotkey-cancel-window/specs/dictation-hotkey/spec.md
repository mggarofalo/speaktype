## MODIFIED Requirements

### Requirement: Pressing another key while holding the hotkey cancels
In hold mode with a modifier hotkey, a key press SHALL send a cancel request (see `dictation-session`) when all of these hold: the hotkey is held; its key code is not the hotkey's own; it is not the synthetic F19 the app posted; and either it came within 0.5 s of the hotkey going down, or it carries a modifier other than the hotkey's own. The hotkey SHALL then count as released. This SHALL NOT apply in toggle mode or to the chord hotkey.

#### Scenario: Copying while holding Command
- **WHEN** the hotkey is Right ⌘ in hold mode and the user presses ⌘C within 0.5 s of pressing the hotkey
- **THEN** the recording is cancelled and nothing is transcribed or saved

#### Scenario: Toggle mode is not cancelled
- **WHEN** `recordingMode` is 1 and the user presses ⌘C while recording
- **THEN** recording continues

#### Scenario: Plain letter while holding Option
- **WHEN** the hotkey is Right ⌥ in hold mode, the user has held it for more than 0.5 s, and types "a"
- **THEN** recording continues and the key press reaches the focused app as usual

### Requirement: Quitting SpeakType does not cancel the recording
A ⌘Q key press SHALL NOT cancel the recording when SpeakType is the active app and Command is the only one of Command, Control, Option and Shift held. The quit then finishes the recording (see `app-shell`). A ⌘Q sent while another app is active, or a Q with other modifiers, SHALL still be subject to the cancel rule above.

#### Scenario: ⌘Q in SpeakType
- **WHEN** SpeakType is active, the user holds the Command hotkey and presses ⌘Q
- **THEN** the recording is not cancelled, and is transcribed and saved before the app quits

#### Scenario: ⌘Q in another app
- **WHEN** another app is active and the user presses ⌘Q within 0.5 s of pressing a Command hotkey
- **THEN** the recording is cancelled

## ADDED Requirements

### Requirement: Which modifiers count as extra
For the cancel rule, the modifiers other than the hotkey's own SHALL be Command, Control, Option and Shift, minus the hotkey's own modifier. The Fn flag SHALL NOT count, because arrow, Home/End and function keys carry it without Fn being held.

#### Scenario: Shortcut with an extra modifier later in the recording
- **WHEN** the hotkey is Right ⌘ in hold mode, the user has held it for 2 s, and presses ⇧⌘4
- **THEN** the recording is cancelled

#### Scenario: Arrow key while holding Option
- **WHEN** the hotkey is Right ⌥ in hold mode, the user has held it for 2 s, and presses the Left Arrow key
- **THEN** recording continues
