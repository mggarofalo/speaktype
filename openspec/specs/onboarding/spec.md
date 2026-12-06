# onboarding Specification

## Purpose

Defines the first-run flow shown until onboarding is complete: the Welcome, Globe key and Permissions steps, and what finishes onboarding.

## Requirements

### Requirement: Three onboarding steps
Until `hasCompletedOnboarding` is true, the main window SHALL show onboarding in 3 steps: Welcome, The Globe Key, and Permissions. The current step SHALL NOT be saved, so a relaunch starts again at Welcome. Launching with the argument `--uitesting` SHALL mark onboarding complete.

#### Scenario: Relaunch mid-way
- **WHEN** the user quits on the Permissions step and relaunches
- **THEN** onboarding starts again at Welcome

### Requirement: Welcome step
The Welcome step SHALL introduce SpeakType as "Voice to text, powered by AI. Private. Fast. Offline." with the cards "Private", "Fast" and "Universal", and "Get Started" SHALL move to the next step.

#### Scenario: Get Started
- **WHEN** the user clicks "Get Started"
- **THEN** The Globe Key step appears

### Requirement: Globe key step
The Globe Key step SHALL ask the user to change macOS's "Press 🌐 key to" setting to "Do Nothing", with "Open Keyboard Settings" opening the Keyboard pane of System Settings. "Continue" SHALL always be enabled and SHALL NOT check the setting.

#### Scenario: Skipping the advice
- **WHEN** the user clicks "Continue" without changing the setting
- **THEN** the Permissions step appears

### Requirement: Permissions step
The Permissions step SHALL show "Microphone" and "Accessibility", each with a green checkmark when granted or an "Allow" button. The microphone "Allow" SHALL show the macOS prompt when access has not been decided, and open the Microphone privacy pane when it was denied or restricted. The Accessibility "Allow" SHALL ask macOS to prompt for Accessibility.

#### Scenario: Microphone denied earlier
- **WHEN** microphone access was denied and the user clicks its "Allow"
- **THEN** System Settings opens on the Microphone privacy pane

### Requirement: Finishing onboarding
The Permissions step SHALL recheck both permissions every 0.5 seconds and when the app becomes active. "Continue" SHALL be disabled, with a lock icon, until both are granted; it SHALL then set `hasCompletedOnboarding` to true and show the main view.

#### Scenario: Only the microphone granted
- **WHEN** the microphone is granted and Accessibility is not
- **THEN** "Continue" stays disabled

#### Scenario: Both granted
- **WHEN** both permissions are granted and the user clicks "Continue"
- **THEN** the main view appears and onboarding does not show again
