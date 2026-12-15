# Proposal

## Why

Any change to the selected microphone, whether the user picks one or the app falls back when a device is plugged or unplugged, rebuilds the capture session immediately. During a dictation that stops the running session and swaps in an unstarted one, so the recording silently stops receiving audio and the transcript ends where the device changed. The fallback also overwrites the stored preference, so plugging the preferred microphone back in does not switch back to it.

## What Changes

- The stored preference (`selectedAudioDeviceId`) changes only when the user picks a microphone in Settings → Audio. Falling back to another device because the preferred one is missing does not overwrite it, and when the preferred device is connected again it becomes the device in use again.
- A change of device in use during a recording no longer touches the running capture session. The session is rebuilt for the new device when the next recording starts. The recording in progress keeps capturing from the device it started with.
- Out of scope:
  - Continuing capture on a different device after the device in use is unplugged mid-recording. That recording keeps the audio captured before the unplug, as it does today; switching inputs inside a running recording risks the WAV writer failing on a format change and needs testing on real hardware.
  - Changes to the Settings → Audio layout.

Stored data: no new keys. `selectedAudioDeviceId` keeps its meaning (the device the user chose) and existing values are read as the preference, so nothing needs migrating. The difference is that the app stops overwriting it on fallback.

Engines: neither; this is audio capture only.

## Capabilities

### Modified Capabilities

- `audio-capture`: microphone selection and device list updates.
