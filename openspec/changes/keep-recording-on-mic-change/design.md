# Design

All changes are in `AudioRecordingService` (main actor by the target default; the capture session itself runs on `audioQueue`).

- `preferredDeviceId` (new, private): the user's choice, loaded from and saved to `selectedAudioDeviceId`. Only `selectDevice(_:)` changes it.
- `selectedDeviceId` (existing, now `private(set)`): the device in use, always `resolveSelection(devices:persistedId: preferredDeviceId)` over the connected devices. Its `didSet` no longer persists anything.
- `sessionDeviceId` (new, private): the device the current capture session was built for.
- `static func shouldRebuildSession(sessionDeviceId:selectedDeviceId:isRecording:) -> Bool` (new, pure): true when the devices differ and no recording is running. `selectedDeviceId`'s `didSet` and `startRecording` both use it, so a change during a recording is applied at the next start.
- `applyDeviceList(_:)` (new, internal): takes the connected devices as `[AudioDevice]` and updates the device in use from the preference. `fetchAvailableDevices()` calls it after discovery; tests call it directly.
- Settings → Audio calls `selectDevice(_:)` instead of assigning `selectedDeviceId`.

Testing: the rebuild decision, preference persistence and fallback-then-return are unit-tested through the pure function and `applyDeviceList`. Real plugging and unplugging during a dictation needs a manual check on the owner's Mac.
