# Proposal

## Why

Transcribe Audio copies the chosen file to the system temporary folder under its original name, and that copy becomes the history entry's recording. A second file with the same name overwrites the first entry's audio, and macOS may purge the temporary folder, so History later says "Audio file missing". When a picked file can't be copied, the original is transcribed and saved as the entry's recording, so deleting the entry would delete the user's own file. Failures are shown as if they were transcripts ("Error: …" with Copy and Paste), a dropped file that fails to copy is ignored silently, and the screen shows the raw engine text while History stores the cleaned text.

## What Changes

- An imported file is copied into `~/Library/Application Support/SpeakType/Recordings/` under a unique name, `imported-<UUID>-<original name>`, and that copy is transcribed and saved to History. The original is never touched.
- When the copy fails, for a picked or a dropped file, nothing is transcribed and the screen shows an error. The original file is never transcribed or saved as a recording.
- Errors are shown as an error message, without Copy and Paste.
- The screen shows the cleaned transcript, the same text History stores. A file whose cleaned transcript is empty shows "No speech detected" and saves nothing.
- The Recordings folder location moves to one shared helper used by both the recorder and the importer.
- Out of scope:
  - Moving or migrating files already saved in the temporary folder. Existing entries keep pointing where they point today.
  - Deleting or expiring recordings. Imported copies are kept like dictation recordings, including when transcription fails.
  - The Dashboard's hidden file importer, which nothing can open (excluded from the baseline specs too).

Stored data: new imported recordings are written to the existing Recordings folder. No database, journal, model file or UserDefaults key changes. Existing history entries whose recording is in the temporary folder are left as they are.

Engines: both whisper.cpp and WhisperKit; the change is in how the file reaches them, not in transcription.

## Capabilities

### Modified Capabilities

- `file-transcription`: where chosen files are stored, what happens when copying fails, and how errors and results are shown.
