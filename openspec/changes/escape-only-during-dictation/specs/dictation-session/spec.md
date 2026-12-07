## MODIFIED Requirements

### Requirement: Escape key handling
Escape SHALL be detected both in other apps and in SpeakType's own windows. In SpeakType's own windows, the recorder's key monitor SHALL consume Escape only while a dictation is recording, transcribing, or loading its model; otherwise Escape SHALL reach the window as usual. Escape in other apps SHALL never be consumed.

#### Scenario: Escape in another app with no dictation
- **WHEN** no dictation is running and the user presses Escape in another app
- **THEN** SpeakType does nothing and the other app receives Escape

#### Scenario: Escape in History after a dictation
- **WHEN** a dictation has finished, the user types in History's search field and presses Escape
- **THEN** the search field is cleared

#### Scenario: Escape while a model loads from Settings
- **WHEN** no dictation is running, a model is loading because the user switched it in Settings, and the user presses Escape in a SpeakType window
- **THEN** the window receives Escape

#### Scenario: Escape in a SpeakType window during a dictation
- **WHEN** a dictation is recording and the user presses Escape in SpeakType's main window
- **THEN** the dictation stops as described in "Escape while recording" and the window does not receive Escape
