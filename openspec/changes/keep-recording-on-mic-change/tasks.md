# Tasks

## 1. Refactor (behaviour unchanged)

- [ ] 1.1 Extract `applyDeviceList(_:)` from `fetchAvailableDevices()` so the selection update can be unit-tested; tests stay green.

## 2. Keep the preference and the recording

- [ ] 2.1 Split the stored preference (`preferredDeviceId`, changed only by `selectDevice(_:)`) from the device in use; fallback no longer persists, and the preferred device is used again when it reconnects. Settings → Audio uses `selectDevice(_:)`. Unit tests for persistence, fallback and return.
- [ ] 2.2 Add `shouldRebuildSession(sessionDeviceId:selectedDeviceId:isRecording:)` and use it so a device change during a recording rebuilds the session at the next recording start, not mid-recording. Unit tests for the decision.

## 3. Manual check

- [ ] 3.1 On the owner's Mac: start a dictation with a USB mic, plug in AirPods mid-sentence, finish speaking; the whole sentence is transcribed. Pick a different mic in Settings during a dictation (toggle mode); the dictation keeps recording and the next one uses the new mic. Unplug the USB mic, then plug it back in; Settings → Audio shows it selected again.
