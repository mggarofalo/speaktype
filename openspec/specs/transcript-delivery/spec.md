# transcript-delivery Specification

## Purpose

Defines how a finished dictation reaches the app the user was typing in: copying to the clipboard, the synthetic ⌘V paste, restoring the user's previous clipboard, and the clipboard-only path when Accessibility is not granted.

## Requirements

### Requirement: Paste into the app that was in front
When a dictation produces text and Accessibility is granted, the app SHALL:

1. Save a copy of every item on the clipboard, with every data type each item holds.
2. Replace the clipboard with the transcript as plain text.
3. Close the recorder panel.
4. Reactivate the app that was in front at the most recent hotkey start request, including one that was ignored.
5. Wait 0.5 seconds, then post ⌘V as synthetic key events.
6. Wait 1 more second, then put the saved clipboard back.

#### Scenario: Dictating into a text editor
- **WHEN** a text editor was in front, the clipboard held an image, and the user dictates "hello"
- **THEN** "hello" is pasted into the text editor and the image is back on the clipboard about 1.5 seconds later

### Requirement: Clipboard restore never overwrites newer content
The saved clipboard SHALL be put back only when nothing has written to the clipboard since the transcript was copied, judged by the pasteboard's change count. When something has, the restore SHALL be skipped. A saved clipboard that was empty SHALL be restored by clearing the clipboard. After a restore attempt, whether it ran or was skipped, the saved copy SHALL be discarded, so a second restore does nothing.

#### Scenario: User copies during the paste delay
- **WHEN** the user copies other text in the second between the paste and the restore
- **THEN** the clipboard keeps the user's new text

#### Scenario: Clipboard was empty
- **WHEN** the clipboard was empty before the dictation
- **THEN** the clipboard is empty again after the restore

### Requirement: Clipboard-only delivery without Accessibility
When Accessibility is not granted, the app SHALL put the transcript on the clipboard, close the panel, and stop there. It SHALL NOT paste, SHALL NOT restore the previous clipboard, and SHALL NOT show any message about it at this point.

#### Scenario: Accessibility revoked
- **WHEN** Accessibility is not granted and the user dictates "hello"
- **THEN** the clipboard holds "hello" and nothing is pasted
