# release-tooling Specification

## Purpose

Defines the owner's release command, `make release`: its preconditions, how the version is chosen from Conventional Commits, the build and test gate, and the branch, pull request, merge and tag sequence. Also covers the script that fetches the vendored whisper.cpp framework.

## Requirements

### Requirement: Release preconditions
`make release` (which runs `scripts/release.sh`) SHALL refuse to start, with an error, unless all of these hold: it runs from the project root; `gh` is installed and authenticated; the current branch is `main`; there are no uncommitted changes to tracked files (untracked files are allowed); and `main` matches `origin/main` after a fetch. It SHALL also refuse when the tag for the new version already exists locally or on `origin`.

#### Scenario: Dirty tree
- **WHEN** a tracked file has uncommitted changes and the owner runs `make release`
- **THEN** the script lists the changes, exits with an error and changes nothing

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
`make release DRY_RUN=1` SHALL print the current and new version and build number, the bump level and why, the branch and tag it would use, and the commits since the last tag, and SHALL then exit without changing anything. A dry run SHALL still run every precondition check first. Any non-empty `DRY_RUN` value, including `0`, SHALL mean a dry run, and `VERSION` SHALL win over `BUMP` when both are set.

#### Scenario: Dry run
- **WHEN** the owner runs `make release DRY_RUN=1`
- **THEN** the plan is printed and no branch, commit or tag is created

### Requirement: Build and test gate
Before changing anything, the script SHALL fetch the whisper.cpp framework if missing, build the Release configuration, and run the `speaktypeTests` unit tests. A failure SHALL print the first 20 error lines, name the log file under `/tmp`, and stop. `./scripts/release.sh --skip-checks` SHALL skip this gate with a warning; `make release` has no way to pass it.

#### Scenario: Failing unit test
- **WHEN** a unit test fails during `make release`
- **THEN** no branch, commit or tag is created

### Requirement: Branch, pull request, merge, then tag
The script SHALL create `chore/release-v<version>`, set every `MARKETING_VERSION` to the new version and every `CURRENT_PROJECT_VERSION` to the current build number plus 1, commit `chore: release v<version>`, push, and open a pull request to `main` listing the commits since the previous tag. It SHALL then merge it with a merge commit, update `main`, delete the release branch locally and on `origin`, and push the tag `v<version>` on the merge commit.

#### Scenario: Successful release
- **WHEN** the release of 1.2.0 succeeds
- **THEN** `main` has a merge commit containing `chore: release v1.2.0`, and `v1.2.0` points at that merge commit

### Requirement: Merge retries
The script SHALL try the merge up to 5 times, 5 seconds apart. If every attempt fails, it SHALL stop without tagging and tell the owner to merge by hand and then tag `main`.

#### Scenario: Merge refused
- **WHEN** all 5 merge attempts fail
- **THEN** the branch and commit are pushed, no tag exists, and the script says how to finish by hand

### Requirement: Vendored whisper.cpp framework
`scripts/fetch-whisper-xcframework.sh` SHALL download `whisper-v1.8.7-xcframework.zip` from the ggml-org/whisper.cpp v1.8.7 GitHub release and install `whisper.xcframework` into `Vendor/WhisperCPP/`. It SHALL do nothing when the framework is already there, and SHALL fail when run outside the project root or when the archive has no `whisper.xcframework`. `make build`, `make test`, `make test-unit` and `make install` SHALL run it first.

#### Scenario: Fresh checkout
- **WHEN** the framework is missing and the owner runs `make test-unit`
- **THEN** the framework is downloaded before the tests build
