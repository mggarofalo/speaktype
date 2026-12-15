# update-check Specification

## Purpose

Defines how SpeakType finds newer versions from the repository's git tags, the opt-in automatic check, the manual check, the update window, skipping a version and reminders. There is no in-app installer; the update window links to the release page, where the notarized disk image is.

## Requirements

### Requirement: Versions come from repository tags
An update check SHALL read the tags of `mggarofalo/speaktype` from `https://api.github.com/repos/mggarofalo/speaktype/tags`, 100 per page, with the headers `Accept: application/vnd.github+json`, `X-GitHub-Api-Version: 2022-11-28` and `User-Agent: SpeakType`. It SHALL read pages until one holds fewer than 100 tags. If page 10 is full, the check SHALL fail rather than decide from an incomplete list. A non-2xx response SHALL fail the check.

#### Scenario: Two pages of tags
- **WHEN** page 1 holds 100 tags and page 2 holds 3
- **THEN** the check considers all 103 tags

#### Scenario: Too many tags
- **WHEN** pages 1 to 10 each hold 100 tags
- **THEN** the check fails

### Requirement: Latest stable version
Only tags that are strict semantic versions, optionally prefixed with "v", and have no pre-release part SHALL count. Build metadata after "+" SHALL be allowed and SHALL NOT affect ordering. Versions SHALL be compared numerically by major, minor and patch, with no limit on the size of each number. A check with no stable tag SHALL fail.

#### Scenario: Pre-releases ignored
- **WHEN** the tags are v1.1.3, v1.2.0-beta.1 and "nightly"
- **THEN** the latest stable version is 1.1.3

#### Scenario: Numeric order
- **WHEN** the tags are v1.9.0 and v1.10.0
- **THEN** the latest stable version is 1.10.0

### Requirement: Update availability
An update SHALL be available when the latest stable tag is newer than the installed version (`CFBundleShortVersionString`). Each version SHALL link to its release page, `https://github.com/mggarofalo/speaktype/releases/tag/<tag>`.

#### Scenario: Same version installed
- **WHEN** the installed version is 1.1.3 and the latest stable tag is v1.1.3
- **THEN** no update is available

#### Scenario: Release page link
- **WHEN** the latest stable tag is v1.2.0
- **THEN** its link is `https://github.com/mggarofalo/speaktype/releases/tag/v1.2.0`

### Requirement: Automatic checks are opt-in
Automatic checks SHALL be off until the user turns on "Automatically check for updates" (`autoUpdate`) in Settings or "Automatically check for new version tags" in the update window, which share that key. When on, the app SHALL check silently at launch if 24 hours have passed since the last successful check, recorded in `lastUpdateCheckDate`. A silent check SHALL NOT show its result in Settings, and a silent failure SHALL show nothing.

#### Scenario: Fresh install
- **WHEN** the user has never turned on automatic checks
- **THEN** the app makes no network request for updates at launch

### Requirement: Manual check
"Check for Updates" in Settings → General → Updates SHALL show "Checking..." and be disabled while a check runs; a second check while one runs SHALL be ignored. It SHALL then show "SpeakType <version> is available.", "SpeakType <version> is up to date." or, on failure, "Unable to check for updates. Try again later." A failed check SHALL NOT change the last check date.

#### Scenario: Offline
- **WHEN** the Mac is offline and the user clicks "Check for Updates"
- **THEN** Settings shows "Unable to check for updates. Try again later."

### Requirement: Manual check ignores skipping
A manual check SHALL report the latest version even if the user skipped it, and SHALL open the update window when an update is available.

#### Scenario: Manual check after skipping
- **WHEN** the user skipped 1.2.0 and clicks "Check for Updates" while 1.2.0 is the latest tag
- **THEN** Settings shows "SpeakType 1.2.0 is available." and the update window opens

### Requirement: Update window
The update window ("Software Update") SHALL say "A new version of SpeakType is available" and "SpeakType <version> has been tagged. You currently have <installed>.", say where the installer is, and offer:

- "Skip This Version": store the version in `skippedVersion`, forget the available update, clear the status line in Settings, and close.
- "Remind Me Later": record the time in `lastUpdateReminderDate` and close.

#### Scenario: Skipping
- **WHEN** the user clicks "Skip This Version" for 1.2.0
- **THEN** `skippedVersion` is "1.2.0" and the window closes

### Requirement: Reminders after silent checks
A silent check SHALL NOT surface the skipped version, but SHALL surface a newer one. A silent check that finds an update SHALL open the window only if 24 hours have passed since the last reminder. Opening the window SHALL record the reminder time.

#### Scenario: Reminder within a day
- **WHEN** the window was shown 3 hours ago and a silent check finds the same update
- **THEN** the window does not open again

#### Scenario: Newer than the skipped version
- **WHEN** the user skipped 1.2.0, no reminder was shown in the last 24 hours, and a silent check finds 1.3.0
- **THEN** the update window shows 1.3.0

### Requirement: Where the installer is
Under the heading "Signed installer", the update window SHALL say "Each release is published on GitHub as a disk image signed and notarized by Apple. Open the <tag> release page to download it."

#### Scenario: Update to v1.2.0
- **WHEN** the window shows the update tagged v1.2.0
- **THEN** it says "Open the v1.2.0 release page to download it."

### Requirement: Open Release Page
The update window's "Open Release Page" SHALL open the tag's release page in the browser and SHALL leave the window open.

#### Scenario: Opening the release page
- **WHEN** the user clicks "Open Release Page" for v1.2.0
- **THEN** `https://github.com/mggarofalo/speaktype/releases/tag/v1.2.0` opens and the window stays open
