## ADDED Requirements

### Requirement: The selected model starts loading at launch
When the app has finished launching and the UserDefaults key `selectedModelVariant` is not empty, the app SHALL start loading that model in the background for the selected engine, without waiting for a hotkey press. The launch load SHALL follow the rules of every other load. A launch load that fails SHALL show no message. When `selectedModelVariant` is empty, nothing SHALL be loaded at launch. Quitting while the launch load runs SHALL wait for it to end.

#### Scenario: Launch with a downloaded model selected
- **WHEN** the app launches with `selectedModelVariant` set to a model that is downloaded for the selected engine
- **THEN** the model starts loading before any hotkey press, and a first dictation made after the load ends does not wait for a model load

#### Scenario: Launch with no model selected
- **WHEN** the app launches with `selectedModelVariant` empty
- **THEN** no model load starts

#### Scenario: Launch with a model that is not downloaded
- **WHEN** the app launches with `selectedModelVariant` set to a model that is not downloaded for the selected engine
- **THEN** the launch load fails without showing anything, and the first hotkey press behaves as it does for a model that is not downloaded
