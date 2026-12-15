# release-tooling Specification

## Purpose

Defines the owner's release command, `make release`: its preconditions, how the version is chosen from Conventional Commits, the unit-test and notarized-DMG gate, the branch, pull request, merge and tag sequence, and the GitHub Release that carries the DMG. Also covers how the app is signed, where signing can run, and the script that fetches the vendored whisper.cpp framework.

## Requirements

### Requirement: Release preconditions
`make release` (which runs `scripts/release.sh`) SHALL refuse to start, with an error, unless all of these hold: it runs from the project root; `gh` is installed and authenticated; `scripts/dmg.sh --preflight` passes; the current branch is `main`; there are no uncommitted changes to tracked files (untracked files are allowed); and `main` matches `origin/main` after a fetch. It SHALL also refuse when the tag for the new version already exists locally or on `origin`.

#### Scenario: Dirty tree
- **WHEN** a tracked file has uncommitted changes and the owner runs `make release`
- **THEN** the script lists the changes, exits with an error and changes nothing

#### Scenario: No notary key
- **WHEN** Apple rejects the notary key and the owner runs `make release`
- **THEN** the script exits with an error before creating a branch

### Requirement: Version from Conventional Commits
With no level or version given, the bump SHALL be inferred from the commits since the tag `v<current MARKETING_VERSION>`, or from all history if that tag is missing:

- major, when a subject has `!` before its colon (for example `feat!:` or `fix(ui)!:`) or a commit body has a line starting `BREAKING CHANGE:` or `BREAKING-CHANGE:`;
- minor, when a subject starts `feat:` or `feat(<scope>):`;
- patch, otherwise.

#### Scenario: A feature since the last tag
- **WHEN** the current version is 1.1.3 and the commits since v1.1.3 include `feat(ui): add export`
- **THEN** the new version is 1.2.0

### Requirement: Forced and pinned versions
`BUMP=major|minor|patch` SHALL force a level and `VERSION=x.y.z` SHALL pin a version, which must be three dot-separated numbers. A forced or pinned version that differs from the inferred one SHALL print a warning and continue.

#### Scenario: Forced patch over a feature
- **WHEN** the same commits exist and the owner runs `make release BUMP=patch`
- **THEN** the script warns that the commits suggest minor (v1.2.0) and releases 1.1.4

#### Scenario: Invalid pinned version
- **WHEN** the owner runs `make release VERSION=1.2`
- **THEN** the script exits with "Version must be semver (e.g. 1.2.3), or one of: major minor patch"

### Requirement: Dry run
`make release DRY_RUN=1` SHALL print the current and new version and build number, the bump level and why, the branch and tag it would use, the DMG it would publish, and the commits since the last tag, and SHALL then exit without changing anything. A dry run SHALL still run every precondition check first. Any non-empty `DRY_RUN` value, including `0`, SHALL mean a dry run, and `VERSION` SHALL win over `BUMP` when both are set.

#### Scenario: Dry run
- **WHEN** the owner runs `make release DRY_RUN=1`
- **THEN** the plan is printed and no branch, commit, tag or DMG is created

### Requirement: Build and test gate
Before pushing anything, the script SHALL fetch the whisper.cpp framework if missing, run the `speaktypeTests` unit tests, and build the notarized disk image with `scripts/dmg.sh`, all from the version bump commit. A test failure SHALL print the first 20 error lines and name the log file under `/tmp`. `./scripts/release.sh --skip-checks` SHALL skip the unit tests with a warning and SHALL still build the disk image; `make release` has no way to pass it.

#### Scenario: Failing unit test
- **WHEN** a unit test fails during `make release`
- **THEN** nothing is pushed and no tag is created

### Requirement: Branch, pull request, merge, then tag
Once the gate passes, the script SHALL push the release branch, open a pull request to `main` listing the commits since the previous tag, merge it with a merge commit, update `main`, delete the release branch locally and on `origin`, push the tag `v<version>` on the merge commit, and run `scripts/publish-release.sh <version>`.

#### Scenario: Successful release
- **WHEN** the release of 1.2.0 succeeds
- **THEN** `main` has a merge commit containing `chore: release v1.2.0`, `v1.2.0` points at that merge commit, and the GitHub Release for `v1.2.0` has the asset `SpeakType-1.2.0.dmg`

### Requirement: Merge retries
The script SHALL try the merge up to 5 times, 5 seconds apart. If every attempt fails, it SHALL stop without tagging and tell the owner to merge by hand, then tag `main`, push the tag and run `make release-dmg VERSION=<version>`.

#### Scenario: Merge refused
- **WHEN** all 5 merge attempts fail
- **THEN** the branch and commit are pushed, no tag exists, and the script says how to finish by hand

### Requirement: Vendored whisper.cpp framework
`scripts/fetch-whisper-xcframework.sh` SHALL download `whisper-v1.8.7-xcframework.zip` from the ggml-org/whisper.cpp v1.8.7 GitHub release and install `whisper.xcframework` into `Vendor/WhisperCPP/`. It SHALL do nothing when the framework is already there, and SHALL fail when run outside the project root or when the archive has no `whisper.xcframework`. `make build`, `make test`, `make test-unit` and `make install` SHALL run it first.

#### Scenario: Fresh checkout
- **WHEN** the framework is missing and the owner runs `make test-unit`
- **THEN** the framework is downloaded before the tests build

### Requirement: Developer ID signing
The app target SHALL be signed with the "Developer ID Application" identity of team 649367BDD4 in both the Debug and Release configurations, so both have the same designated requirement and macOS permission grants carry between them. The Release configuration SHALL also enable the hardened runtime, request a secure timestamp, and omit the `get-task-allow` entitlement. The Debug configuration SHALL leave the hardened runtime off.

#### Scenario: Release build
- **WHEN** the owner runs `make build-release`
- **THEN** the app and every framework inside it are signed by team 649367BDD4 with the hardened runtime flag, and `codesign --verify --deep --strict` passes

#### Scenario: Same identity in Debug
- **WHEN** a Debug build and a Release build are compared with `codesign -d -r-`
- **THEN** both print the same designated requirement

### Requirement: Signing session
`scripts/signing-session.sh xcodebuild|codesign ARGS…` SHALL run the named tool with the given arguments, directly when `build-signing` is not on `PATH`. Any other tool name SHALL exit with status 2 and a usage line. Every `xcodebuild` call in the Makefile and in `scripts/` SHALL go through it.

#### Scenario: Unknown tool
- **WHEN** `scripts/signing-session.sh ls` is run
- **THEN** it prints the usage line and exits with status 2

### Requirement: Signing on the Mac mini
When `build-signing` is on `PATH`, `scripts/signing-session.sh` SHALL run the tool through `build-signing run` and point it at the keychain printed by `build-signing keychain`: through `OTHER_CODE_SIGN_FLAGS`, keeping the project's own flags, for `xcodebuild`, and through `--keychain` for `codesign`.

#### Scenario: Unit tests from a shell that cannot sign
- **WHEN** `build-signing` is installed and the owner runs `make test-unit` from a shell that cannot sign on its own
- **THEN** the tests build, sign and run

### Requirement: Notarized disk image
`make dmg` (which runs `scripts/dmg.sh`) SHALL build the Release configuration and produce `dist/SpeakType-<version>.dmg`, named for the built app's `CFBundleShortVersionString`. The image SHALL hold `speaktype.app` and a link to `/Applications` in a volume named "SpeakType", and SHALL be signed with the Developer ID identity, notarized by Apple and stapled. The script SHALL upload nothing and SHALL NOT create, move or push a branch or tag.

#### Scenario: Building version 1.2.0
- **WHEN** the owner runs `make dmg` on a checkout of version 1.2.0
- **THEN** `dist/SpeakType-1.2.0.dmg` exists and `xcrun stapler validate` accepts it

### Requirement: Checks around notarization
Before submitting to Apple, `scripts/dmg.sh` SHALL stop with an error if the app's signature does not verify, is not a Developer ID signature from team 649367BDD4, lacks the hardened runtime or a secure timestamp, or carries `get-task-allow`. If Apple does not accept the submission, it SHALL print the end of Apple's log, name the full log under `/tmp`, and exit with an error. After stapling, it SHALL fail if `stapler validate` or Gatekeeper (`spctl`) refuses the image.

#### Scenario: Notarization refused
- **WHEN** Apple answers a submission with a status other than Accepted
- **THEN** the script prints the end of Apple's log, exits with an error, and nothing is stapled

### Requirement: Disk image provenance
When the checkout has no uncommitted changes to tracked files, `scripts/dmg.sh` SHALL write the git tree it built from to `dist/SpeakType-<version>.dmg.tree`. Otherwise it SHALL write no such file and SHALL warn that the DMG cannot be published.

#### Scenario: Clean checkout
- **WHEN** the owner runs `make dmg` on a clean checkout of version 1.2.0
- **THEN** `dist/SpeakType-1.2.0.dmg.tree` holds the tree of `HEAD`

#### Scenario: Uncommitted changes
- **WHEN** a tracked file is modified and the owner runs `make dmg`
- **THEN** the DMG is built, no `.tree` file exists, and the script warns that it cannot be published

### Requirement: Notarization credentials
Notarization SHALL authenticate with an App Store Connect API key described by `~/.config/speaktype-release/notary.env`, which sets `NOTARY_KEY_PATH` (the `.p8` file), `NOTARY_KEY_ID` and `NOTARY_ISSUER_ID`. Neither that file nor the key SHALL be in the repository, and the scripts SHALL NOT print their values.

#### Scenario: Missing configuration
- **WHEN** `~/.config/speaktype-release/notary.env` does not exist and the owner runs `make dmg`
- **THEN** the script exits with an error naming that file, before building

### Requirement: Signing and notarization preflight
`scripts/dmg.sh` SHALL check, before building, that the configuration file exists and sets all three values, that the key file is readable, that Apple accepts the key, and that the Developer ID identity can sign a file. It SHALL exit with an error naming the first check that fails. `scripts/dmg.sh --preflight` SHALL run only these checks.

#### Scenario: Preflight passes
- **WHEN** the key and the identity are in place and `scripts/dmg.sh --preflight` runs
- **THEN** it prints "Signing identity and notary key are ready." and builds nothing

### Requirement: Publishing the disk image
`scripts/publish-release.sh <version>` SHALL attach `dist/SpeakType-<version>.dmg` to the GitHub Release for tag `v<version>`, and SHALL refuse when that tag does not exist locally or on `origin`. When no release exists for the tag, it SHALL create one titled "SpeakType <version>" with GitHub's generated notes. When one exists, it SHALL replace the asset of the same name and make sure the release is not a draft. It SHALL never create or move a tag.

#### Scenario: Running it twice
- **WHEN** the release for `v1.2.0` already has `SpeakType-1.2.0.dmg` and the script runs again
- **THEN** the asset is replaced and the release stays published

### Requirement: Only the tag's code is published
`scripts/publish-release.sh` SHALL upload an existing DMG only when its `.tree` file equals the tag's tree and its stapled ticket validates. Otherwise it SHALL build one with `scripts/dmg.sh`, which requires the checkout to have the tag's tree and no uncommitted changes; if it does not, the script SHALL stop and print `git checkout v<version> && make release-dmg VERSION=<version>`.

#### Scenario: DMG from other code
- **WHEN** `dist/SpeakType-1.2.0.dmg` was built from a tree that is not the tree of `v1.2.0`, and the checkout is not at `v1.2.0`
- **THEN** nothing is uploaded and the script says to check out `v1.2.0`

#### Scenario: Another pull request merged during a release
- **WHEN** `make release` tags a merge commit whose tree differs from the tree the DMG was built from
- **THEN** a new DMG is built and notarized from the tag before uploading

### Requirement: Finishing a tagged release
`make release-dmg VERSION=x.y.z` SHALL run `scripts/publish-release.sh x.y.z`. When `make release` fails after the tag is pushed, it SHALL say that the tag is pushed and its DMG is not on GitHub, and SHALL print that command.

#### Scenario: Upload fails
- **WHEN** the tag `v1.2.0` is pushed and the upload fails
- **THEN** the script prints "Finish with: make release-dmg VERSION=1.2.0" and exits with an error

### Requirement: Nothing is left behind before the push
Any failure between creating the release branch and pushing it SHALL return the checkout to `main`, delete the local release branch, say that nothing was pushed, and stop.

#### Scenario: Notarization refused
- **WHEN** Apple refuses to notarize the disk image during `make release`
- **THEN** nothing is pushed, no tag is created, the local release branch is deleted and the checkout is back on `main`

### Requirement: Version bump commit
After the preconditions and before the gate, the script SHALL create `chore/release-v<version>` locally, set every `MARKETING_VERSION` to the new version and every `CURRENT_PROJECT_VERSION` to the current build number plus 1, and commit `chore: release v<version>`.

#### Scenario: Bumping 1.1.4 build 31 to 1.2.0
- **WHEN** the release of 1.2.0 starts from version 1.1.4, build 31
- **THEN** the commit sets the version to 1.2.0 and the build number to 32
