# AGENTS.md

Descended from [karansinghgit/speaktype](https://github.com/karansinghgit/speaktype), but **no longer in GitHub's fork network** (`isFork: false`, no parent). `main` here = upstream + this repo's patches; build from `main`.

## Build, Sign & Install

The app is signed with **Developer ID Application: Michael Garofalo (649367BDD4)**, in Debug and in Release. Build through the Makefile:

```bash
make build-release   # scripts/build-release.sh → build/release-derived/…/speaktype.app
make test-unit
make install         # build-release, then ditto into /Applications
```

**Build prerequisite:** the whisper.cpp engine links a vendored `whisper.xcframework` (local SwiftPM package `Vendor/WhisperCPP`). The 48MB binary is **gitignored** — on a fresh checkout run `scripts/fetch-whisper-xcframework.sh` once before building, or the package fails to resolve. The make targets and `scripts/build-beta.sh` run it automatically.

**Every `xcodebuild` goes through `scripts/signing-session.sh`.** On a Mac you are logged in to, it is a pass-through. On the headless Mac mini, agent shells run in launchd's System session, where the identity is out of reach and `xcodebuild test` cannot reach the test runner. There the script runs the tool through `build-signing run` and names the signing keychain. The symptom of calling `xcodebuild` bare from an agent shell on the mini is `No signing certificate "Developer ID Application" found`.

If you only need to compile and have no identity at all, pass `CODE_SIGN_IDENTITY=-`. Never install a build signed that way (see TCC below).

Signing constraints (load-bearing — do not "tidy" these):

| | Debug | Release |
| --- | --- | --- |
| Identity / team | Developer ID Application / 649367BDD4 | same |
| `ENABLE_HARDENED_RUNTIME` | NO | YES |
| `CODE_SIGN_INJECT_BASE_ENTITLEMENTS` | default | NO |
| `OTHER_CODE_SIGN_FLAGS` | — | `--timestamp` |

- **One identity for both configurations.** TCC grants (Accessibility, Microphone) are tied to the designated requirement, which for a Developer ID build is the bundle id plus the team. `make run` (Debug) and `make install` (Release) share a bundle id, so two identities would invalidate each other's grants. `codesign -d -r-` prints the same requirement for both; keep it that way.
- **The identity is a target build setting, not a command-line override.** `CODE_SIGN_IDENTITY="Developer ID Application"` on the `xcodebuild` command line also reaches the Swift package targets, which reject it ("conflicting provisioning settings"). `CODE_SIGN_IDENTITY=-` is the one value they accept.
- **Hardened runtime is on in Release and off in Debug.** The unit tests are loaded into the app (`TEST_HOST`) and the test bundle is signed ad hoc, which library validation refuses: with it forced on, the run ends in "Failed to load the test bundle". Release needs it for notarization. With a Team ID the embedded `whisper.framework`, `WhisperKit.framework` and the Transformers framework load fine — the old "Library not loaded" crash came from having no team, not from the hardened runtime as such.
- **`CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO` in Release.** Without it Xcode adds `get-task-allow` to any build that is not an archive, and Apple refuses to notarize an app that has it.
- **Passing `OTHER_CODE_SIGN_FLAGS` on the command line replaces the project's value** unless it starts with `$(inherited)`. Dropping `--timestamp` that way also fails notarization. `scripts/signing-session.sh` does this correctly; use it.
- **The hardened runtime needs the entitlements that are already in `speaktype.entitlements`** (`device.audio-input`, `automation.apple-events`). Removing either breaks recording or media pausing in the installed app only, never in a Debug run.

The self-signed "SpeakType Local Dev" certificate is retired. Nothing uses it; do not bring it back for Debug.

## Releases

`make release` is the whole process, run on the Mac mini. It bumps the version, builds a notarized DMG, lands the bump on `main` through a pull request, tags the merge commit, and attaches the DMG to a GitHub Release for the tag.

```bash
make release                # bump inferred from the commits
make release BUMP=minor     # force major / minor / patch
make release VERSION=1.2.3  # pin an exact version
make release DRY_RUN=1      # print the plan and the commit list, change nothing

make dmg                          # notarized DMG of this checkout in dist/, nothing uploaded
make release-dmg VERSION=1.2.3    # finish a tagged release whose DMG is not on GitHub
```

**One-time setup on the machine that releases** (neither item is in the repository):

- The Developer ID identity, in the login keychain or, on the mini, imported by a human with `build-signing import-identity`.
- An App Store Connect API key for notarization, described by `~/.config/speaktype-release/notary.env` (mode 600):

  ```bash
  NOTARY_KEY_PATH=/Users/you/.config/speaktype-release/AuthKey_XXXXXXXXXX.p8
  NOTARY_KEY_ID=XXXXXXXXXX
  NOTARY_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
  ```

  Never print, log or commit these. `scripts/dmg.sh --preflight` checks both items without building.

**The version comes from the commit subjects**, read as [Conventional Commits](https://www.conventionalcommits.org/) over the range since the last tag:

| Commits since the last tag | Bump |
| --- | --- |
| `feat!:`, `fix!:`, any type with `!`, or a `BREAKING CHANGE:` footer | major |
| `feat:` (scopes fine — `feat(ui):`) | minor |
| everything else — `fix:`, `chore:`, `docs:`, `refactor:` | patch |

This is why commit subjects are worth getting right: a feature committed as `chore:` ships as a patch. That already happened once — v1.0.34 carried a `feat:` and went out as a patch bump because the level was chosen by hand. Merge commits are scanned but decide nothing on their own, since their subject is `Merge pull request #N from …`; the underlying `feat:` in the same range is what registers.

Forcing a level that contradicts the commits still works, but prints a warning first.

Run it from a clean, synced `main`. The script refuses otherwise, and those refusals are the point — they are cheaper than unwinding a half-cut release.

What it does, in order, and why the shape is load-bearing:

1. **Preconditions**, including `scripts/dmg.sh --preflight`: the identity can sign and Apple accepts the notary key.
2. **Bump commit on a local `chore/release-vX.Y.Z` branch.** Nothing is pushed yet.
3. **Unit tests, then the notarized DMG, both from that commit.** `scripts/dmg.sh` builds Release, checks the signature, makes the image with `hdiutil`, signs it, submits it with `notarytool --wait`, staples it and checks it with `stapler` and `spctl`.
4. **Push, PR, merge, tag.** The `main` ruleset requires a pull request and has **no bypass actors**, so nothing can be pushed straight to `main`. The tag goes on the merge commit, so tags sit on `main` rather than on a branch that gets deleted seconds later. (`v1.0.33` and `v1.0.34` disagree about this for historical reasons; everything from `v1.0.35` on is consistent.)
5. **Upload.** `scripts/publish-release.sh` creates the GitHub Release and attaches `SpeakType-X.Y.Z.dmg`.

- **Notarize before pushing, not after tagging.** A tag cannot be moved, and the app's update check reads tags. A release that failed notarization after tagging would be a version users are told about and cannot download. In this order the same failure costs a local branch, which the script deletes before it exits ("Nothing was pushed").
- **The DMG is built from the bump commit; the tag names the merge commit.** They hold the same files unless another PR merged in the seconds between. `dmg.sh` writes the git tree it built from to `dist/SpeakType-X.Y.Z.dmg.tree`, and `publish-release.sh` uploads a DMG only when that equals the tag's tree — otherwise it rebuilds from the tag. This is also why a DMG built with uncommitted changes gets no `.tree` file and can never be published.
- **`--skip-checks` skips the unit tests only.** The DMG is the release; it is always built.

When it stops part-way, it says what to do. The two cases that leave something behind:

- **Merge failed:** the branch and bump commit are pushed. Merge the PR by hand, then from `main`: `git tag vX.Y.Z && git push origin vX.Y.Z && make release-dmg VERSION=X.Y.Z`.
- **Upload failed** (the tag is pushed, the DMG is not on GitHub): `make release-dmg VERSION=X.Y.Z`. Later, from another commit: `git checkout vX.Y.Z` first. It is safe to run twice.

Only the DMG carries a stapled ticket. The app inside is covered by the same notarization but has no ticket of its own stapled to it; stapling one would need a second submission, for the app alone, before the DMG is made. Not done, because nothing here needs a first launch with no network.

## TCC / Permission Gotchas

- If the signature identity ever changes, the Accessibility toggle in System Settings still **shows enabled** but `AXIsProcessTrusted` returns false → the app falls back to clipboard-only output instead of pasting. Fix: `tccutil reset Accessibility com.mggarofalo.speaktype`, relaunch, re-grant.
- That happens **once** when an install moves from the old self-signed build (v1.1.4 and earlier) to a Developer ID build: run the `tccutil` line, relaunch, and grant Accessibility and Microphone again. It also happens to any build signed ad hoc (`CODE_SIGN_IDENTITY=-`), whose identity changes on every rebuild — which is why those are never installed.
- Models live in `~/Library/Application Support/SpeakType/huggingface/` (see `ModelStorage`). Upstream used `~/Documents/huggingface/`; `ModelStorage.migrateFromDocumentsIfNeeded()` moves a legacy install on launch. Don't reintroduce Documents paths — `~/Documents` is TCC-protected (terminal/agent processes can't read it, and files copied out of it carry a `com.apple.macl` xattr until stripped with `xattr -rc`).

## Transcription Engines

Two engines sit behind `TranscriptionEngine` / `TranscriptionEngineSelection` (`speaktype/Services/TranscriptionEngine.swift`), selectable in Settings → General and via the `transcriptionEngine` default (`whisperkit` | `whispercpp`):

- **whisper.cpp (Metal) — the default.** Measured ~10–15× faster than CoreML for the *same* large-v3-turbo model on Apple Silicon (sub-second vs ~5s on short clips); the CoreML framework overhead, not the silicon, was the bottleneck. `WhisperCppEngine` (actor) calls the vendored xcframework via the `WhisperCPP` package. GGML models live in `~/Library/Application Support/SpeakType/whispercpp/` (`WhisperCppModelStorage`), auto-downloaded per variant from HuggingFace `ggerganov/whisper.cpp`.
- **WhisperKit (CoreML) — kept selectable.** The original engine; CoreML models under `…/SpeakType/huggingface/` (`ModelStorage`).

Both share the model-picker UI via `ModelCatalogService` + the `ModelManager` facade (forwards to the active engine's `ModelDownloadService` / `GgmlModelDownloadService`). `AIModel.variant` is the canonical id across both; each model carries both a CoreML `variant` and a `ggmlFilename`.

`WhisperService` owns the observable UI state and routes load/transcribe to the active engine. Per-transcription RTF is logged to `AppLogger.transcription` with a `[compute=…]` tag for benchmarking.

### whisper.cpp API traps

Three of these have already shipped as user-visible breakage. They share a shape: the C API returns *success* while doing nothing useful.

- **Never set `params.detect_language`.** It does not mean "auto-detect" — it means *detect the language and stop*. `whisper_full` returns 0 having emitted zero segments, so the transcript is `""` and the UI says "No speech detected". Auto-detect is requested by leaving `params.language` nil, which detects **and then transcribes**. Pinned by `WhisperCppParamsTests`; the seam it tests (`WhisperCPPContext.makeParams`) exists for that purpose.
- **Free the context before the process exits.** ggml tears down its global Metal device in a static destructor during `exit()` and asserts `[rsets->data count] == 0` — "you haven't deallocated all Metal resources before exiting". The engine is a process-lifetime singleton, so nothing drops the context on its own; `AppDelegate.applicationShouldTerminate` does it explicitly. Remove that and ⌘Q aborts after any dictation. It uses `.terminateLater` rather than blocking on a semaphore because the target sets `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, and parking the main thread to await main-actor work deadlocks.
- **`whisper_full_default_params` defaults `language` to `"en"`, not nil.** Anything wanting auto-detect must overwrite it per call.

Model presence is engine-specific: ask `ModelManager.isDownloaded(variant:)`, never `ModelDownloadService.shared.downloadProgress` directly. That service only knows about CoreML models, so on the whisper.cpp path (the default) it reports every model as missing — which is exactly how a machine with a 1.6 GB model on disk ended up permanently showing "Model not downloaded".

English-only (`.en`) models ignore the language setting entirely — whisper.cpp emits English from them whatever is requested (verified: `auto`, `en`, and `fr` all returned English). `LanguagePreferences` resolves them to `"en"` and the UI disables the picker rather than letting the control silently do nothing.

## Compute Units (WhisperKit/CoreML engine only)

On the WhisperKit path, `WhisperService` routes the audio encoder and text decoder to `.cpuAndGPU`, not WhisperKit's default Neural Engine (override via the `debugComputeUnits` default). Measured on this hardware (large-v3_turbo, 16s clip, whisperkit-cli): ANE 3m08s vs GPU 56s load, identical output — ANE's CoreML specialization pass dominates load time. Don't "fix" this back to `ModelComputeOptions()` defaults. (Irrelevant to the whisper.cpp engine, which is the default and far faster regardless.)

## Upstream Relationship

The repo has since left the fork network, and the warning that used to sit here came true: upstream [#78](https://github.com/karansinghgit/speaktype/pull/78) merged first, but [#77](https://github.com/karansinghgit/speaktype/pull/77) is **closed and cannot be reopened**. Contributing upstream again means a fresh fork and a new PR — there is no link left to push a branch through.

Patches still get their own branch off `main`, which is what keeps that option open.

## Debugging

- `MiniRecorderView` writes a timestamped flow log to `/tmp/speaktype_debug.log` (hotkey → record → transcribe) — check it before instrumenting anything.
- Unified logging subsystem is `com.mggarofalo.speaktype` (`make logs` streams it).
- Recordings are kept at `~/Library/Application Support/SpeakType/Recordings/`. A transcription bug is usually reproducible straight from the offending `.wav` — far faster than trying to re-speak it, and it separates "bad audio" from "bad decode" in one step. Note the WAVs are `WAVE_FORMAT_EXTENSIBLE`, which Python's `wave` module refuses; parse the chunks manually or use `afinfo`.
- **`print()` from a test does not reach `xcodebuild`'s output.** A throwaway XCTest is the best way to drive the engine against a real file, but have it write results to a file — otherwise the test passes and you see nothing.
- **`make test` fails on a healthy tree.** The two `speaktypeUITests` cases need assistive access the test runner is not granted. Use `make test-unit` as the real gate; before blaming a change for a UI-test failure, confirm it fails identically on a stashed tree.
- Driving the app from a script mostly does not work — `osascript`/System Events lack assistive access here, so UI changes need a human to look at them. Say so plainly rather than implying a UI was verified.

## OpenSpec

Specs live in `openspec/specs/<capability>/spec.md`; proposed changes in `openspec/changes/<change>/`. `openspec/config.yaml` holds the rules every change follows. The OpenSpec skills (`/openspec-propose`, `/openspec-apply-change`, `/openspec-archive-change`, …) are in `.claude/skills/` and `.agents/skills/`; the `openspec` CLI (`brew install openspec`) does the same from a shell. `.agents/skills/` and the `.claude/skills/openspec-*` links are generated by `openspec init`; don't hand-edit them.

- **Spec before code.** A `feat` or `fix` that changes behaviour starts with an OpenSpec change (proposal, delta specs, design if needed, tasks) committed on its branch before the implementation. Pure refactoring, docs, tooling and dependency bumps don't need one.
- **Naming.** Name the change `<slug>` (e.g. `export-csv`), matching the branch `<type>/<slug>`, so change, branch and PR line up.
- **Validate.** `openspec validate <change> --strict` passes before the PR is opened.
- **Archive on the branch.** When every task is done, run `openspec archive <change> -y` as the last commit on the implementing branch, before the merge, so code and specs land in one commit. Never archive in a separate PR after merge.
