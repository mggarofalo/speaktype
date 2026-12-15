# Proposal

## Why

Once the recorder panel exists, its local key monitor consumes every Escape pressed in any SpeakType window, whether or not a dictation is running. Escape therefore never reaches History's search field (which clears on Escape), the spoken-language popover, sheets or dialogs. The monitor is only removed when the panel's view disappears, which an ordered-out panel may never trigger.

## What Changes

- In SpeakType's own windows, the recorder's key monitor consumes Escape only while a dictation is recording, transcribing or loading its model, the same states in which Escape does something to the dictation. Otherwise Escape reaches the window as usual.
- Escape in other apps is unchanged: SpeakType watches it but never consumes it.
- Out of scope: what Escape does to a running dictation (unchanged), and the lifetime of the monitors themselves.

Stored data: none.

Engines: neither.

## Capabilities

### Modified Capabilities

- `dictation-session`: Escape key handling.
- `spoken-language`: the picker's Escape no longer depends on the recorder panel.
