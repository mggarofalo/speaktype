# Design

## Signing

| | Debug | Release |
| --- | --- | --- |
| `CODE_SIGN_IDENTITY` | Developer ID Application | Developer ID Application |
| `DEVELOPMENT_TEAM` | 649367BDD4 | 649367BDD4 |
| `ENABLE_HARDENED_RUNTIME` | NO | YES |
| `CODE_SIGN_INJECT_BASE_ENTITLEMENTS` | default | NO |
| `OTHER_CODE_SIGN_FLAGS` | none | `--timestamp` |

One identity for both configurations is what keeps the permission grants. macOS stores a grant against the app's designated requirement, which for a Developer ID build is the bundle identifier plus the team; the hardened runtime is not part of it. Measured on both builds: the requirement is identical. `make run` (Debug) and `make install` (Release) use the same bundle identifier, so two identities would make them fight over the grants.

Debug keeps the hardened runtime off because the unit tests are loaded into the app, and the test bundle is signed ad hoc. With the hardened runtime on, library validation would refuse it.

The identity lives in the app target's build settings, not on the `xcodebuild` command line: a command-line `CODE_SIGN_IDENTITY` also reaches the Swift package targets, which reject it ("conflicting provisioning settings").

Xcode adds `get-task-allow` to a build that is not an archive. Apple refuses to notarize an app that has it, so Release sets `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO`.

A build with no Developer ID at hand (an agent that only needs to compile) passes `CODE_SIGN_IDENTITY=-`, which the package targets do accept.

## Scripts

Each script does one job. None of them is Swift; nothing here runs on the main actor.

- `scripts/signing-session.sh xcodebuild|codesign ARGS…` owns the answer to "where can this Mac sign?". With `build-signing` installed (the Mac mini) it runs the tool in the user's Background session and names the signing keychain; elsewhere it runs the tool directly.
- `scripts/build-release.sh` owns the Release build and where its product lands. The Makefile asks it for the path.
- `scripts/dmg.sh` owns the artifact: build, check the signature, `hdiutil`, sign, notarize, staple, verify. No git, no upload. It records the git tree it built from beside the DMG.
- `scripts/publish-release.sh VERSION` owns the GitHub Release: upload the DMG if it was built from the tag's tree, otherwise build it first.
- `scripts/release.sh` keeps version, branch, pull request and tag, and calls the others.

## Order of a release

Preconditions → bump commit on a local branch → unit tests → notarized DMG → push → pull request → merge → tag → upload.

Notarizing before the push was chosen over notarizing after the tag. A tag cannot be moved, and the update check reads tags, so a release that fails notarization after tagging would leave a version users are told about and cannot download. Before the push, the same failure leaves a local branch, which the script deletes.

The DMG is built from the bump commit, and the tag names the merge commit. They hold the same files unless another pull request merged in the seconds between. The `.tree` file beside the DMG makes that checkable: `publish-release.sh` compares it with the tag's tree and rebuilds from the tag when they differ.

After the tag, only the upload can fail. `make release-dmg VERSION=x.y.z` finishes it, and is safe to run twice.

## The disk image

`hdiutil create -format UDZO` over a folder holding `speaktype.app` and a link to `/Applications`. `create-dmg` was dropped: it is not installed on the mini and lays out the window by scripting Finder.

The DMG is signed, submitted with `notarytool submit --wait` using the API key (`--key`, `--key-id`, `--issuer`), then stapled. Notarizing the DMG covers the app inside it.

## Update window

`AppVersion.sourceURL` becomes `releaseURL`, `https://github.com/mggarofalo/speaktype/releases/tag/<tag>`. GitHub serves that page for a tag with no release too (checked on v1.1.4), so older tags and a release whose upload is pending still get a working link. The check keeps reading tags.

`AppVersion` is a value type; `UpdateSheet` is a SwiftUI view on the main actor. The URL is covered by `AppVersionTests`. The window's wording is covered by a manual check, since UI tests cannot drive the app here.
