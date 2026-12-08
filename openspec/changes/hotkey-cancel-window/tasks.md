## 1. Refactor

- [ ] 1.1 Move the combo-cancel decision into a pure static function with unchanged behaviour, and record when the hotkey went down

## 2. Fix

- [ ] 2.1 Cancel on a key without an extra modifier only within 0.5 s of the hotkey going down
- [ ] 2.2 Unit tests for the window, extra modifiers, Fn arrow keys and the existing exclusions

## 3. Verify

- [ ] 3.1 Manual check: hold Right ⌥, wait, type "a" — recording continues; ⌘C right after pressing a ⌘ hotkey cancels
