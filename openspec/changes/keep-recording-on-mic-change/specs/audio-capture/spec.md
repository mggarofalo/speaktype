## MODIFIED Requirements

### Requirement: Microphone selection
The input device list SHALL contain every connected microphone except devices whose name contains "Microsoft Teams", ignoring case. The microphone the user picks in Settings → Audio SHALL be stored by its unique ID under the UserDefaults key `selectedAudioDeviceId` and restored at launch; only the user's pick SHALL change it.

#### Scenario: Stored microphone unplugged
- **WHEN** the stored USB microphone is unplugged
- **THEN** `selectedAudioDeviceId` still holds the USB microphone (see "Falling back keeps the preference")

#### Scenario: Picking a microphone
- **WHEN** the user picks "USB Microphone" in Settings → Audio
- **THEN** `selectedAudioDeviceId` holds its unique ID and it is used from then on, including after a relaunch

#### Scenario: Only a Teams device
- **WHEN** no device was ever stored and the only input device is "Microsoft Teams Audio"
- **THEN** the list is empty and no device is selected

### Requirement: Device list updates
The device list SHALL refresh when a device is connected or disconnected. A change of the device in use SHALL rebuild the capture session for it when no recording is running, and otherwise when the next recording starts; a running recording SHALL keep capturing from the device it started with. Settings → Audio SHALL list the devices by name, mark the device in use, show "No input devices found" when the list is empty, and offer "Refresh Devices".

#### Scenario: Plugging in a headset
- **WHEN** the user plugs in a USB headset while Settings → Audio is open
- **THEN** the headset appears in the list

#### Scenario: Preferred microphone reconnects during a dictation
- **WHEN** the preferred USB microphone is plugged in while a dictation is recording from the built-in microphone
- **THEN** the dictation keeps recording from the built-in microphone to the end, and the next dictation uses the USB microphone

#### Scenario: Same microphone unplugged and plugged back in
- **WHEN** the USB microphone in use is unplugged and later plugged back in
- **THEN** the next dictation builds a new capture session for it and records audio

#### Scenario: User picks another microphone during a dictation
- **WHEN** the user picks a different microphone in Settings → Audio while a dictation is recording
- **THEN** the dictation keeps its audio to the end and the next dictation uses the picked microphone

## ADDED Requirements

### Requirement: Falling back keeps the preference
The device in use SHALL be the stored device when it is connected, otherwise the first device in the list, without changing the stored ID. When the stored device is connected again, it SHALL become the device in use again. When no device remains, the device in use SHALL stay as it was.

#### Scenario: Falling back to the built-in microphone
- **WHEN** the stored USB microphone is unplugged
- **THEN** the first remaining device is used and `selectedAudioDeviceId` still holds the USB microphone

#### Scenario: Stored microphone plugged back in
- **WHEN** the USB microphone is plugged back in after the app fell back to the built-in microphone
- **THEN** the USB microphone is used again and shown as selected
