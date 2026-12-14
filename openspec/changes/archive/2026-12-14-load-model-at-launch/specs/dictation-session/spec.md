## MODIFIED Requirements

### Requirement: Model warm-up when the panel is created
When the recorder panel is first created, the app SHALL start the audio capture session in advance and, if a model is selected, make sure it is loaded: reuse the model the launch load (see `transcription`) loaded, join that load while it runs, or start a new background load. A load failure at this point SHALL be logged only. While a model is loading, the panel SHALL show only "Warming up model...", hiding the stop button, meter and menus even if a recording is in progress.

#### Scenario: First dictation after launch
- **WHEN** the user presses the hotkey for the first time after launch with a downloaded model selected, after the launch load has ended
- **THEN** the panel does not show "Warming up model..." and transcription starts without a model load

#### Scenario: First dictation while the launch load is still running
- **WHEN** the user presses the hotkey while the launch load is still running
- **THEN** the panel shows "Warming up model..." and transcription waits for that load rather than starting a second one

#### Scenario: The launch load failed
- **WHEN** the model could not be loaded at launch and has since become loadable, and the user presses the hotkey for the first time
- **THEN** the model starts loading as the panel is created
