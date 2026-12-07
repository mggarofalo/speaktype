# history-storage Specification

## Purpose

Defines how transcripts and statistics are stored: the SQLite database, adding, editing, deleting and clearing entries, search and paging, the recovery journal that makes writes survive crashes, the single-writer lock, waiting for history on quit, and the one-time import from the old UserDefaults storage.

## Requirements

### Requirement: History database
History SHALL be stored in the SQLite database `~/Library/Application Support/SpeakType/history.sqlite`, in WAL mode with full synchronous writes and a 5-second busy timeout. Each entry SHALL hold an ID, a date, the transcript, the recording's duration in seconds, and optionally the recording file, the model's display name, the transcription time and the detected language code. Entries saved before the detected language existed SHALL still load, with no language.

#### Scenario: A saved dictation
- **WHEN** a dictation of "hello world" lasting 2.4 seconds with Whisper Small is saved
- **THEN** the database holds an entry with that transcript, 2.4 seconds, the recording file and "Whisper Small"

### Requirement: Adding and editing entries
Adding an entry SHALL clean the transcript (see `transcription`) and SHALL save nothing when the cleaned text is empty. Re-transcribing an entry SHALL replace its transcript, model name and transcription time, keep its date, duration, recording and detected language, and update its word count in the statistics. Updating an entry that no longer exists SHALL do nothing.

#### Scenario: Empty transcript
- **WHEN** an entry is added with the transcript "[BLANK_AUDIO]"
- **THEN** nothing is saved

### Requirement: Statistics outlive history entries
Every added entry SHALL also add a statistics record with its ID, date, word count (whitespace-separated words) and duration. Deleting an entry or clearing all history SHALL NOT remove statistics records. Clearing all history SHALL NOT delete recording files.

#### Scenario: Clear all
- **WHEN** the user has 10 entries and clears all history
- **THEN** History is empty, the statistics still count 10 transcriptions, and the recording files remain

### Requirement: Deleting an entry deletes its recording
Deleting an entry SHALL also delete its recording file. The app SHALL record the file's device, inode and creation time in the same database transaction that deletes the entry, and SHALL later remove the file only if it still matches. If a different file now sits at that path, it SHALL be kept. A missing file SHALL not be an error.

#### Scenario: File replaced at the same path
- **WHEN** the entry was deleted from the database but removing its recording failed, a new file is then written at that path, and the delete is retried
- **THEN** the new file is kept

### Requirement: Search and paging
History SHALL be listed newest first, ordered by date and then by ID. A page SHALL hold between 1 and 500 entries, with a default of 50. Search SHALL trim the text and match it anywhere in the transcript, ignoring case and accents, treating `%`, `_` and `\` literally. A page query SHALL return the total number of matching entries along with the page.

#### Scenario: Accent-insensitive search
- **WHEN** the user searches "cafe" and an entry says "Meet at the Café"
- **THEN** that entry is found

#### Scenario: Literal percent
- **WHEN** the user searches "50%"
- **THEN** only entries containing "50%" are found

### Requirement: Writes are journalled and replayed in order
Every add, update, delete and clear SHALL be queued in order and written first to a recovery journal, `history.sqlite.pending-mutations.json` (format version 1), before it is applied to the database. An operation SHALL be removed from the journal only after the database has committed it. At launch, operations left in the journal SHALL be replayed in order.

#### Scenario: Quit before a save lands
- **WHEN** the app is killed after a dictation is journalled but before the database write
- **THEN** the next launch saves the dictation to history

### Requirement: Replays are idempotent and ordered
Each operation SHALL have its own ID, recorded in the database when applied, so replaying an operation already applied changes nothing. When an operation fails, later operations SHALL wait behind it rather than run ahead.

#### Scenario: Crash after commit
- **WHEN** the app stops after the database commits an add but before the journal is updated
- **THEN** on the next launch the replay does not create a second entry or a second statistics record

#### Scenario: Failed save blocks later deletes
- **WHEN** an add fails and the user then deletes another entry
- **THEN** the delete waits until the add has been saved

### Requirement: A journal that cannot be read is kept
When the journal exists but cannot be read, has an unsupported version, or contains duplicate operation IDs, the app SHALL leave the file untouched, SHALL make no history writes, and SHALL show the problem until a retry reads it successfully.

#### Scenario: Corrupt journal
- **WHEN** the journal file contains invalid JSON at launch
- **THEN** the file is preserved, new dictations are kept in memory only, and the recovery banner shows the error

### Requirement: Only one running copy writes history
The app SHALL take an exclusive lock on `history.sqlite.pending-mutations.json.lock` at launch and hold it until it exits. A second running copy SHALL be able to browse history but SHALL NOT write it; its writes SHALL wait in memory only, with the message "History saving is active in another copy of SpeakType. Close it, then retry saves."

#### Scenario: Two copies running
- **WHEN** a second copy of SpeakType saves a dictation while the first is running
- **THEN** the second copy shows the "History saving is active in another copy" message and keeps the dictation queued

### Requirement: Taking over the lock
Only "Retry saves" or quitting SHALL try the lock again. When a retry gets it, the app SHALL reload the statistics, merge the journal's operations ahead of its own, and save them.

#### Scenario: First copy closed
- **WHEN** the first copy quits and the user clicks "Retry saves" in the second
- **THEN** the second copy saves its queued dictations after any left in the journal

### Requirement: Recovery banner
While a history save problem exists, the History screen SHALL show a banner that cannot be dismissed. Its title SHALL be "Unsaved history changes: <n>" when n operations are waiting, or "History recovery needs attention" when none are. It SHALL show the error and a "Retry saves" button that retries the waiting operations and then refreshes the list.

#### Scenario: Retry after fixing permissions
- **WHEN** a delete failed because the recording could not be removed, the user fixes the permission and clicks "Retry saves"
- **THEN** the entry, which left History when the database delete committed, now also has its recording removed, and the banner disappears

### Requirement: Quitting waits for history
When the user quits, the app SHALL wait for every running transcription and its history save, then retry any waiting operations once. If operations still could not be saved, or the journal cannot be read, the app SHALL stay open and show the alert "SpeakType could not finish saving history" with the reason and the button "Keep SpeakType Open".

#### Scenario: Quit with an unsaved change
- **WHEN** one history change cannot be saved and the user presses ⌘Q
- **THEN** the app stays open and the alert's reason begins "1 history change could not be saved."

### Requirement: Quit failure message
With operations still waiting, the reason SHALL read "<n> history change(s) could not be saved." followed by the error when there is one. With an unreadable journal and nothing waiting, it SHALL read "History recovery journal: History recovery journal: <error>".

#### Scenario: Unreadable journal
- **WHEN** the journal is corrupt, nothing is queued, and the user quits
- **THEN** the alert's reason starts "History recovery journal: History recovery journal:"

### Requirement: Import from the old storage
On first use of the database, the app SHALL import the history entries stored as JSON under the UserDefaults key `history_items`, and the statistics under `history_stats_entries`, or build statistics from the entries when none or an empty list is stored. If `history_items` cannot be decoded, the import SHALL fail every time and history SHALL not load. The import SHALL keep every field exactly and SHALL leave the old UserDefaults values in place as a recovery copy.

#### Scenario: Upgrading from UserDefaults storage
- **WHEN** an install with 30 entries in `history_items` first opens the database
- **THEN** History shows the 30 entries and `history_items` still exists

### Requirement: Import runs once
The import SHALL run in one transaction and SHALL record the marker `legacy_import_v1`, so it never runs again. A failed import SHALL roll back and be retried on the next attempt.

#### Scenario: Entry deleted after import
- **WHEN** an imported entry is deleted and the app restarts
- **THEN** it is not imported again
