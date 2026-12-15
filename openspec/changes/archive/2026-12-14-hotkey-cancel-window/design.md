## Context

`AppDelegate.handleModifierComboEvent` cancels a hold-mode recording on any keyDown that carries a modifier flag. With a modifier hotkey held, that is every keyDown.

## Decisions

- **Time window, not modifier comparison alone.** Comparing modifiers alone ("cancel only with a modifier other than the hotkey's") would stop ⌘C from cancelling a ⌘ hotkey, so every ⌘ shortcut would start a dictation that gets transcribed and pasted. A shortcut's key follows the modifier within a fraction of a second; dictation lasts longer. The user chose a 0.5 s window.
- **Extra modifiers are Command, Control, Option and Shift, minus the hotkey's own.** Fn is not counted: arrow, Home/End and function keys carry the Fn flag on their own, so counting it would cancel on an arrow key.
- **The window is measured from the hotkey-down handled by `handleHotkeyStateChange`**, using system uptime, and compared with the keyDown event's timestamp (also uptime).
- **The decision is a pure static function** (`AppDelegate.shouldCancelForKeyPress`) so it can be unit tested without event monitors. The refactor lands first with today's behaviour, then the behaviour changes.

## Risks

- A shortcut typed slowly (modifier held more than 0.5 s before the key) now starts a dictation instead of cancelling. Adding Shift or another modifier still cancels.
