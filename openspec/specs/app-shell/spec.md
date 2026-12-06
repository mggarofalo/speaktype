# app-shell Specification

## Purpose

Defines the app around the features: running in the background, the main window and sidebar, the menu bar item, the Dock icon and launch-at-login settings, appearance, the Settings layout, and the order of work when the app quits.

## Requirements

### Requirement: Runs in the background
SpeakType SHALL keep running when its last window closes, so the hotkey keeps working. Closing the main window SHALL NOT quit the app.

#### Scenario: Closing the window
- **WHEN** the user closes the main window
- **THEN** the app keeps running and the hotkey still starts dictation

### Requirement: Main window
The main window SHALL open at 1200 by 800 points with a hidden title bar. It SHALL show onboarding until `hasCompletedOnboarding` is true, and the main view afterwards. The main view SHALL have a sidebar with "Dashboard", "Transcribe Audio", "History", "Statistics", "AI Models" and "Settings", in that order, starting on Dashboard unless the first-run model prompt opens AI Models (see `model-management`). The main window scene SHALL handle the URL `speaktype://open`, which the "Open" buttons use.

#### Scenario: Opening from the menu bar
- **WHEN** onboarding is complete, a model is downloaded, no main window is open, and the user clicks "Open Dashboard" in the menu bar window
- **THEN** the main window opens on Dashboard

### Requirement: Menu bar item
When "Show menu bar icon" (`showMenuBarIcon`, on by default) is on, a waveform item named "SpeakType" SHALL appear in the menu bar. Its window SHALL show the usage summary (see `usage-statistics`), an "Open" button and an "Open Dashboard" button that both open the main window, the 5 newest transcripts under "Last 5 transcripts" (or "No transcripts yet"), and "Quit". Clicking a transcript SHALL copy its full text to the clipboard.

#### Scenario: Copy from the menu bar
- **WHEN** the user clicks the newest transcript in the menu bar window
- **THEN** its full text is on the clipboard

### Requirement: Hiding the Dock icon
"Hide Dock icon" (`hideDockIcon`, off by default) SHALL run the app without a Dock icon when on, and with one when off, applied at launch and when the toggle changes. Turning it on SHALL also turn "Show menu bar icon" on, and that toggle SHALL be disabled while the Dock icon is hidden, with the note "The menu bar icon stays on so you can reach the app."

#### Scenario: Hiding the Dock icon
- **WHEN** the user turns on "Hide Dock icon" while the menu bar icon is off
- **THEN** the Dock icon disappears and the menu bar icon appears

### Requirement: Launch on startup
"Launch on startup" (`launchAtLogin`) SHALL register SpeakType as a login item when turned on and unregister it when turned off. At each launch the setting SHALL be set to match whether macOS actually has SpeakType as a login item, since the user can change it in System Settings. A registration error SHALL be logged and not shown.

#### Scenario: Removed in System Settings
- **WHEN** the user removes SpeakType from Login Items in System Settings and relaunches it
- **THEN** "Launch on startup" shows off

### Requirement: Appearance
Settings → General → Appearance SHALL offer "Light", "Dark" and "System", stored in `appTheme` with System as the default, and SHALL apply the choice at once to the main window and the menu bar window.

#### Scenario: Dark theme
- **WHEN** the user picks "Dark" while macOS is in light mode
- **THEN** the main window turns dark at once

### Requirement: Settings tabs
Settings SHALL have the tabs "General", "Transcription", "Audio" and "Permissions", and SHALL remember the last tab in `selectedSettingsTab`. Transcription SHALL hold the engine, "Spoken Language", "Decoding" (whisper.cpp only) and "Custom Vocabulary". Audio SHALL hold the input device list.

#### Scenario: Reopening Settings
- **WHEN** the user leaves Settings on the Audio tab and opens it again later
- **THEN** the Audio tab is shown

### Requirement: General settings tab
The General tab SHALL hold Appearance; Shortcuts, with "Primary Hotkey", the chord recorder when "Custom Chord" is chosen, and "Recording Mode" with "Hold to record" and "Toggle"; the toggles "Launch on startup", "Show menu bar icon", "Hide Dock icon", "Remove filler words" and "Pause media while recording"; and Updates.

#### Scenario: Hold mode caption
- **WHEN** "Recording Mode" is "Hold to record"
- **THEN** the caption reads "Hold the hotkey down to record, release when done."

#### Scenario: Toggle mode caption
- **WHEN** "Recording Mode" is "Toggle"
- **THEN** the caption reads "Press the hotkey to start recording, press again to stop."

### Requirement: Permissions settings tab
The Permissions tab SHALL show "Microphone Access" and "Accessibility Access", each with a checkmark when granted or an "Enable" button, rechecked every second while shown. The microphone "Enable" button SHALL open the Microphone privacy pane, and the Accessibility one SHALL ask macOS to prompt for Accessibility.

#### Scenario: Granting Accessibility
- **WHEN** the user grants Accessibility in System Settings while the tab is open
- **THEN** a checkmark replaces its "Enable" button within about a second

### Requirement: Quitting finishes in-flight work
When the user quits, the app SHALL resume any media it paused, finish any recording in progress by transcribing and saving it without pasting, refuse new dictations, wait for every running transcription and its history save, save waiting history changes (see `history-storage`), release the transcription model, and only then exit. If history cannot be saved, the app SHALL stay open as `history-storage` describes. A second quit request while this runs SHALL be ignored.

#### Scenario: Quit while recording
- **WHEN** the user quits SpeakType from the menu bar while a dictation is recording
- **THEN** the dictation is transcribed and saved to History, nothing is pasted, and the app then exits
