## MODIFIED Requirements

### Requirement: Update availability
An update SHALL be available when the latest stable tag is newer than the installed version (`CFBundleShortVersionString`). Each version SHALL link to its release page, `https://github.com/mggarofalo/speaktype/releases/tag/<tag>`.

#### Scenario: Same version installed
- **WHEN** the installed version is 1.1.3 and the latest stable tag is v1.1.3
- **THEN** no update is available

#### Scenario: Release page link
- **WHEN** the latest stable tag is v1.2.0
- **THEN** its link is `https://github.com/mggarofalo/speaktype/releases/tag/v1.2.0`

### Requirement: Update window
The update window ("Software Update") SHALL say "A new version of SpeakType is available" and "SpeakType <version> has been tagged. You currently have <installed>.", say where the installer is, and offer:

- "Skip This Version": store the version in `skippedVersion`, forget the available update, clear the status line in Settings, and close.
- "Remind Me Later": record the time in `lastUpdateReminderDate` and close.

#### Scenario: Skipping
- **WHEN** the user clicks "Skip This Version" for 1.2.0
- **THEN** `skippedVersion` is "1.2.0" and the window closes

## ADDED Requirements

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

## REMOVED Requirements

### Requirement: View Source on GitHub
**Reason**: Releases now ship a notarized disk image, so the window links to the release page, where the installer is, instead of the source tree.
**Migration**: Use "Open Release Page". The source for a tag is one click away from its release page.
