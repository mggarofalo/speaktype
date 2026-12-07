# history-browser Specification

## Purpose

Defines the History screen: paging, cards, search, copying, deleting one transcript, clearing all, playing a recording and re-transcribing it. Storage rules are in `history-storage`.

## Requirements

### Requirement: Paged history list
The History screen SHALL list transcripts newest first, 50 per page, with "Previous" and "Next" buttons and "Page N of M", where M is at least 1. The pager SHALL be hidden when the list is empty. The buttons SHALL be disabled when there is no page in that direction or a page is loading. Changing page SHALL stop playback and close the open card.

#### Scenario: 120 transcripts
- **WHEN** History holds 120 transcripts and the user is on the first page
- **THEN** the pager reads "Page 1 of 3" and "Previous" is disabled

### Requirement: History list refresh
The header SHALL show "<n> transcription" or "<n> transcriptions" when the current list, filtered by any search, has at least one; n is the number of matching transcripts. The list SHALL refresh whenever history changes, staying on the current page or moving to the last page that still exists.

#### Scenario: Deleting the last item on the last page
- **WHEN** the user is on page 3 of 3, which holds one transcript, and deletes it
- **THEN** the screen shows page 2 of 2

### Requirement: History cards
Each card SHALL show the day and short month, a preview of up to 280 characters with whitespace collapsed on at most 2 lines, the time, "<n> words", the duration ("<n>s" under 60 seconds, otherwise whole minutes as "<n>m"), a copy button and an expand button.

#### Scenario: A 90-second dictation
- **WHEN** an entry lasted 90 seconds
- **THEN** its card shows "1m"

### Requirement: Open card
Only one card SHALL be open at a time. An open card SHALL show the full, selectable transcript, the model and detected language when known, and the actions Copy, Delete and Re-transcribe. The actions SHALL fold into an "Actions" menu when the window is narrow.

#### Scenario: Opening a second card
- **WHEN** one card is open and the user expands another
- **THEN** the first card closes

### Requirement: Search
The search field ("Search transcriptions") SHALL be focused by ⌘F, cleared by Escape or its clear button, and SHALL search 250 milliseconds after typing stops, from page 1, using the rules in `history-storage`. With no results it SHALL show "No matching transcriptions" and a "Clear Search" button.

#### Scenario: Searching
- **WHEN** the user types "invoice" and pauses
- **THEN** after 250 milliseconds the list shows only matching transcripts, starting at page 1

### Requirement: Empty, loading and error states
The History screen SHALL show "Loading history…" while the first page loads, and "No transcriptions yet" with "Use your recording shortcut to start recording." when there is no history. A load error with no rows SHALL show "Couldn’t load history", the message, "Try Again" and "Dismiss". A load error with rows SHALL show a banner with the message, "Retry" and "Dismiss". A dismissed error SHALL stay hidden until a new error occurs.

#### Scenario: Database unreadable
- **WHEN** the history database cannot be opened
- **THEN** the screen shows "Couldn’t load history" with the error and "Try Again"

### Requirement: Copying a transcript
Copy, from the card or the open card, SHALL put the full transcript on the clipboard and show "Text Copied" for 2 seconds.

#### Scenario: Copy from a card
- **WHEN** the user clicks a card's copy button
- **THEN** the full transcript is on the clipboard and "Text Copied" appears

### Requirement: Deleting one transcript
Delete SHALL ask "Delete Transcript?" with "This removes the transcript and its saved recording, if one is attached." and the buttons "Cancel" and "Delete". Confirming SHALL stop playback, close the card, and delete the entry and its recording (see `history-storage`).

#### Scenario: Confirmed delete
- **WHEN** the user confirms deleting a transcript with a recording
- **THEN** the transcript leaves the list and its recording file is deleted

### Requirement: Clearing all history
"Clear All" SHALL appear only when the current list, filtered by any search, has at least one transcript, and SHALL clear all history, not just the matches. It SHALL ask "Clear All History?" with "This removes saved transcripts from History. Your statistics history and saved audio recordings are kept." and the buttons "Cancel" and "Clear All". Confirming SHALL remove every transcript and return to page 1, keeping statistics and recording files.

#### Scenario: Clear all
- **WHEN** the user confirms Clear All
- **THEN** History shows "No transcriptions yet" while Statistics still shows the old totals

### Requirement: Playing a recording
Opening a card whose recording file exists SHALL load it into a player with a waveform, "Play Audio" / "Pause", "Show in Finder" and an "m:ss / m:ss" position. When the entry has a recording that no longer exists, the card SHALL show "Audio file missing". Playback SHALL stop at the end and return to the start. Leaving the screen, opening another card or searching SHALL stop playback.

#### Scenario: Recording removed outside the app
- **WHEN** the user opens a card whose recording file was deleted in Finder
- **THEN** the card shows "Audio file missing" and no Re-transcribe button

### Requirement: Re-transcribing a recording
An open card whose recording exists SHALL offer "Re-transcribe". While a re-transcription started on this screen runs, the button SHALL be disabled on every card and read "Re-transcribing…" on the card being re-transcribed; leaving the screen forgets this. It SHALL transcribe the recording with the selected model, or the loaded model when none is selected, loading it first if needed, using the language in `transcriptionLanguage`. On success it SHALL update the entry (see `history-storage`).

#### Scenario: Re-transcribe with a better model
- **WHEN** an entry was made with Whisper Tiny and the user re-transcribes it with Whisper Large v3 Turbo selected
- **THEN** the entry shows the new transcript and "Whisper Large v3 Turbo", and keeps its date and duration

### Requirement: No re-transcription while quitting
It SHALL NOT start while the app is quitting.

#### Scenario: Quit in progress
- **WHEN** the app has begun quitting and the user clicks "Re-transcribe"
- **THEN** nothing happens

### Requirement: Re-transcription errors
A failed re-transcription SHALL leave the entry unchanged and show the alert "Re-transcription Failed" with one of these messages:

- "The original recording for this transcript is no longer available."
- "No transcription model is selected."
- "No speech was detected in the recording.", when the cleaned result is empty.
- The error's own description, for any other failure.

#### Scenario: Silence
- **WHEN** re-transcription returns no speech
- **THEN** the alert says "No speech was detected in the recording." and the old transcript stays
