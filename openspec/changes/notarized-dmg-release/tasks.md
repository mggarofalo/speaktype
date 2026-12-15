# Tasks

## 1. Refactor (behaviour unchanged)

- [ ] 1.1 Add `scripts/signing-session.sh` and `scripts/build-release.sh`, and route the Makefile's `xcodebuild` calls, `scripts/release.sh`'s gate, `scripts/build-beta.sh` and `scripts/run-dev.sh` through them. Verify `make -n build-release` and a Release build still work.

## 2. Behaviour

- [ ] 2.1 Sign Debug and Release with the Developer ID identity for team 649367BDD4; turn on the hardened runtime, the secure timestamp and `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO` for Release. Point `scripts/build-beta.sh` at the same identity. Verify the unit tests pass, the Release app loads its embedded frameworks, and Debug and Release have the same designated requirement.
- [ ] 2.2 Add `scripts/dmg.sh` (with `--preflight`) and make `make dmg` call it; remove the `create-dmg` recipe and `dmg-assets/`. Verify a DMG built from the branch passes `stapler validate`, `spctl` and `codesign --verify --deep --strict`.
- [ ] 2.3 Add `scripts/publish-release.sh` and `make release-dmg`. Reorder `scripts/release.sh`: preflight, local bump, unit tests, DMG, push, pull request, merge, tag, publish. Verify `make release DRY_RUN=1` on `main`-like state prints the plan, and that the publish script refuses a DMG whose tree is not the tag's.
- [ ] 2.4 Link the update window to the release page: rename `AppVersion.sourceURL` to `releaseURL`, update `UpdateSheet` wording and `AppVersionTests`. Verify the unit tests pass.
- [ ] 2.5 Rewrite the signing and release sections of `AGENTS.md`.
- [ ] 2.6 Run `openspec validate notarized-dmg-release --strict`. Verify it reports no errors.

## 3. Manual check on the owner's Mac

- [ ] 3.1 Install the first Developer ID build. Run `tccutil reset Accessibility com.mggarofalo.speaktype`, launch, and grant Accessibility and Microphone again. Dictate into TextEdit with whisper.cpp and with WhisperKit: the text must be pasted, not just copied. Quit with ⌘Q and confirm there is no crash report.
- [ ] 3.2 Download the DMG from the GitHub Release in a browser, open it, drag the app to Applications and launch it: macOS must open it without a warning about an unidentified developer.
- [ ] 3.3 With an older version installed, click "Check for Updates": the window must say a signed installer is on the release page, and "Open Release Page" must open `https://github.com/mggarofalo/speaktype/releases/tag/<tag>`.
