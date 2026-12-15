# Proposal

## Why

A release is only a git tag: the app is signed with a self-signed certificate, so there is nothing to download and the update window can only point at source code. The owner now has an Apple Developer account (team 649367BDD4), so a release can ship what macOS expects: a disk image signed with a Developer ID, built with the hardened runtime, notarized by Apple and attached to a GitHub Release.

## What Changes

- The app is signed with "Developer ID Application" for team 649367BDD4 in both Debug and Release. Release also turns on the hardened runtime, a secure timestamp, and drops the `get-task-allow` entitlement. The self-signed "SpeakType Local Dev" certificate is no longer used anywhere.
- `make release` also builds a notarized, stapled `dist/SpeakType-<version>.dmg` and attaches it to a GitHub Release for the tag. It does so before anything is pushed, so Apple refusing to notarize costs a local branch and not a version number.
- `make dmg` builds the same notarized DMG from the current checkout and uploads nothing. It replaces the unsigned `create-dmg` recipe; `dmg-assets/` goes with it.
- `make release-dmg VERSION=x.y.z` finishes a release that is tagged but has no DMG on GitHub.
- Every make-driven `xcodebuild` goes through `scripts/signing-session.sh`, so builds and unit tests work from the headless Mac mini's shells.
- The update window links to the tag's release page instead of its source tree, and says a signed installer is there.
- Out of scope:
  - Installing the update from inside the app (Sparkle or similar). The window still opens a web page.
  - Reading GitHub Releases instead of tags in the update check.
  - Stapling a ticket to the app itself. Only the DMG is stapled; a ticket for the app alone would need a second submission to Apple.
  - A styled DMG window. That needs Finder scripting, which a headless shell cannot do.
  - CI. Releases are built on the owner's Mac mini.

Stored data: nothing the app stores changes. The bundle identifier stays `com.mggarofalo.speaktype`, so UserDefaults, the history database, recordings and models are found as before. macOS ties the Accessibility and Microphone grants to the signing identity, so the first Developer ID build asks for them again, once: `tccutil reset Accessibility com.mggarofalo.speaktype`, relaunch, grant both. Debug and Release share one identity, so it does not happen again.

Engines: neither. The embedded whisper.cpp and WhisperKit frameworks are re-signed with the team identity, which is what lets the hardened runtime load them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `release-tooling`: signing identity, the notarized DMG, the GitHub Release, the order of `make release`, and how to resume.
- `update-check`: the update window links to the release page.

## Impact

- `speaktype.xcodeproj` signing settings; `Makefile`; `scripts/release.sh`; new `scripts/signing-session.sh`, `scripts/build-release.sh`, `scripts/dmg.sh`, `scripts/publish-release.sh`; `scripts/build-beta.sh`, `scripts/run-dev.sh`; `dmg-assets/` removed; `AGENTS.md`.
- `AppVersion`, `UpdateSheet`, `AppVersionTests`.
- A release now needs, on the machine that cuts it: the Developer ID identity, and an App Store Connect API key described by `~/.config/speaktype-release/notary.env`. Neither is in the repository.
- Risk: the hardened runtime is on in Release only, so a restriction it adds (microphone, Apple Events) shows up in the installed app and not in a Debug run. The entitlements file already declares both. Needs a manual check on the owner's Mac.
