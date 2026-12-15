#!/bin/bash
# release.sh — Cut a release: bump the version, notarize the DMG, land the bump
# on main via PR, tag it, and attach the DMG to the tag's GitHub Release.
#
# Usage:
#   ./scripts/release.sh               # infer the bump from Conventional Commits
#   ./scripts/release.sh minor         # force major / minor / patch
#   ./scripts/release.sh 1.2.3         # pin an exact version
#   ./scripts/release.sh --dry-run     # print the plan, change nothing
#   ./scripts/release.sh --skip-checks # skip the unit tests
#
# Bump inference, from the commits since the last tag:
#   feat!: / fix!: / BREAKING CHANGE:  → major
#   feat:                              → minor
#   everything else                    → patch
#
# Order, and why:
#   1. Preconditions, including that signing and notarization can work.
#   2. The bump commit, on a local release branch.
#   3. Unit tests, then the signed, notarized DMG, both from that commit.
#   4. Push, PR, merge, tag.
#   5. Attach the DMG to the tag's GitHub Release.
#
# Nothing is pushed until the DMG exists. Apple refusing to notarize therefore
# costs a local branch, which the script removes, and not a version: a tag
# cannot be moved, and the app's update check would offer a tag with no DMG.
#
# Why the PR dance: the `main` ruleset requires a pull request and has no bypass
# actors, so the bump cannot be pushed straight to main. Tagging after the merge
# means every tag lands on main's merge commit rather than on a branch commit.
# The merge commit has the same tree as the bump commit unless something else
# merged in between; the publish step checks that, and rebuilds if it differs.

set -euo pipefail

PROJECT_FILE="speaktype.xcodeproj/project.pbxproj"
REPO="mggarofalo/speaktype"
BASE_BRANCH="main"

DRY_RUN=false
SKIP_CHECKS=false
BUMP_ARG=""

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=true ;;
    --skip-checks) SKIP_CHECKS=true ;;
    -h|--help) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "❌ Unknown flag: $arg"; exit 1 ;;
    *) BUMP_ARG="$arg" ;;
  esac
done

die() { echo "❌ $1" >&2; exit 1; }

# ── Locate gh ─────────────────────────────────────────────────────────────────
# Not always on PATH for non-interactive shells (Homebrew installs to
# /opt/homebrew/bin, which a bare `sh -c` environment may not include).
GH="$(command -v gh || true)"
[ -n "$GH" ] || [ ! -x /opt/homebrew/bin/gh ] || GH=/opt/homebrew/bin/gh
[ -n "$GH" ] || die "gh is required (brew install gh)."

# ── Preflight ─────────────────────────────────────────────────────────────────
[ -f "$PROJECT_FILE" ] || die "Run this from the project root."

"$GH" auth status >/dev/null 2>&1 || die "gh is not authenticated (gh auth login)."

# The Developer ID identity and the notary key. A release that cannot be signed
# or notarized should stop here, not after the tests.
scripts/dmg.sh --preflight

CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD)
[ "$CURRENT_BRANCH" = "$BASE_BRANCH" ] \
  || die "Release from $BASE_BRANCH (currently on $CURRENT_BRANCH)."

git diff-index --quiet HEAD -- || {
  echo "❌ Uncommitted changes:" >&2
  git status --short >&2
  exit 1
}

echo "🔄 Fetching origin..."
git fetch --quiet origin "$BASE_BRANCH"
[ "$(git rev-parse HEAD)" = "$(git rev-parse "origin/$BASE_BRANCH")" ] \
  || die "$BASE_BRANCH is not in sync with origin/$BASE_BRANCH — pull or push first."

# ── Determine version ─────────────────────────────────────────────────────────
CURRENT_VERSION=$(perl -ne 'print $1 and exit if /MARKETING_VERSION = ([^;]+);/' "$PROJECT_FILE")
MAJOR=$(echo "$CURRENT_VERSION" | cut -d. -f1)
MINOR=$(echo "$CURRENT_VERSION" | cut -d. -f2)
PATCH=$(echo "$CURRENT_VERSION" | cut -d. -f3)

# Commits since the last release. Falls back to all history if the tag is gone.
if git rev-parse "v${CURRENT_VERSION}" >/dev/null 2>&1; then
  RANGE="v${CURRENT_VERSION}..HEAD"
else
  RANGE="HEAD"
fi

# ── Infer the bump from Conventional Commits ──────────────────────────────────
# feat!: / fix!: / any type with ! → major       (breaking)
# feat:                            → minor       (new capability)
# everything else                  → patch
#
# Merge commits are scanned too but never decide anything on their own: their
# subject is "Merge pull request #N from …", so the underlying `feat:` commit in
# the same range is what registers.
infer_level() {
  local subjects bodies feat_count breaking
  subjects=$(git log --format=%s "$RANGE" 2>/dev/null || true)
  bodies=$(git log --format=%B "$RANGE" 2>/dev/null || true)

  # `!` before the colon, or a BREAKING CHANGE footer (spec allows either).
  breaking=$(printf '%s\n' "$subjects" | grep -E '^[a-zA-Z]+(\([^)]*\))?!:' | head -1 || true)
  if [ -n "$breaking" ]; then
    INFER_LEVEL=major
    INFER_REASON="breaking change — ${breaking}"
    return
  fi
  if printf '%s\n' "$bodies" | grep -qE '^BREAKING[ -]CHANGE:'; then
    INFER_LEVEL=major
    INFER_REASON="breaking change — BREAKING CHANGE footer"
    return
  fi

  feat_count=$(printf '%s\n' "$subjects" | grep -cE '^feat(\([^)]*\))?:' || true)
  if [ "$feat_count" -gt 0 ]; then
    INFER_LEVEL=minor
    INFER_REASON="${feat_count} feat: commit(s)"
    return
  fi

  INFER_LEVEL=patch
  INFER_REASON="no feat: or breaking commits"
}

INFERRED=false
case "$BUMP_ARG" in
  "")
    infer_level
    INFERRED=true
    BUMP_SOURCE="inferred — ${INFER_REASON}"
    case "$INFER_LEVEL" in
      major) VERSION="$((MAJOR + 1)).0.0" ;;
      minor) VERSION="${MAJOR}.$((MINOR + 1)).0" ;;
      *)     VERSION="${MAJOR}.${MINOR}.$((PATCH + 1))" ;;
    esac
    LEVEL="$INFER_LEVEL"
    ;;
  patch) VERSION="${MAJOR}.${MINOR}.$((PATCH + 1))"; LEVEL=patch; BUMP_SOURCE="forced" ;;
  minor) VERSION="${MAJOR}.$((MINOR + 1)).0";        LEVEL=minor; BUMP_SOURCE="forced" ;;
  major) VERSION="$((MAJOR + 1)).0.0";               LEVEL=major; BUMP_SOURCE="forced" ;;
  *)
    VERSION="$BUMP_ARG"
    [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
      || die "Version must be semver (e.g. 1.2.3), or one of: major minor patch"
    LEVEL="pinned"
    BUMP_SOURCE="explicit"
    ;;
esac

# A forced or pinned version that disagrees with the commits is usually a
# mistake — v1.0.34 shipped a feat: as a patch that way. Compare the resulting
# versions rather than the level names, so pinning the version inference would
# have produced anyway stays quiet.
if [ "$INFERRED" = false ]; then
  infer_level
  case "$INFER_LEVEL" in
    major) SUGGESTED="$((MAJOR + 1)).0.0" ;;
    minor) SUGGESTED="${MAJOR}.$((MINOR + 1)).0" ;;
    *)     SUGGESTED="${MAJOR}.${MINOR}.$((PATCH + 1))" ;;
  esac
  if [ "$VERSION" != "$SUGGESTED" ]; then
    echo "⚠️  Commits since v${CURRENT_VERSION} suggest ${INFER_LEVEL} (v${SUGGESTED}) — ${INFER_REASON}." >&2
  fi
fi

git rev-parse "v${VERSION}" >/dev/null 2>&1 && die "Tag v${VERSION} already exists locally."
git ls-remote --exit-code --tags origin "v${VERSION}" >/dev/null 2>&1 \
  && die "Tag v${VERSION} already exists on origin."

CURRENT_BUILD=$(perl -ne 'print $1 and exit if /CURRENT_PROJECT_VERSION = (\d+);/' "$PROJECT_FILE")
NEXT_BUILD=$((CURRENT_BUILD + 1))
RELEASE_BRANCH="chore/release-v${VERSION}"

echo ""
echo "📈 v${CURRENT_VERSION} (build ${CURRENT_BUILD}) → v${VERSION} (build ${NEXT_BUILD})"
echo "   bump   : ${LEVEL} (${BUMP_SOURCE})"
echo "   branch : ${RELEASE_BRANCH} → PR → ${BASE_BRANCH}"
echo "   tag    : v${VERSION} on ${BASE_BRANCH} after merge"
echo "   dmg    : dist/SpeakType-${VERSION}.dmg → GitHub Release v${VERSION}"
echo ""
git log --oneline "$RANGE" 2>/dev/null | sed 's/^/   /' || true
echo ""

if [ "$DRY_RUN" = true ]; then
  echo "🧪 Dry run — nothing changed."
  exit 0
fi

# ── Bump on a local release branch ────────────────────────────────────────────
echo "🌿 Creating ${RELEASE_BRANCH}..."
git checkout -q -b "$RELEASE_BRANCH"

# Until the push, a failure leaves nothing behind: back to main, branch gone.
abandon_bump() {
  git checkout -q -f "$BASE_BRANCH"
  git branch -q -D "$RELEASE_BRANCH"
  echo "↩️  Nothing was pushed. Removed the local ${RELEASE_BRANCH}; ${BASE_BRANCH} is as it was." >&2
}
trap abandon_bump EXIT

perl -0pi -e "s/(MARKETING_VERSION = )[^;]+;/\${1}${VERSION};/g" "$PROJECT_FILE"
perl -0pi -e "s/(CURRENT_PROJECT_VERSION = )\d+;/\${1}${NEXT_BUILD};/g" "$PROJECT_FILE"

git add "$PROJECT_FILE"
git commit -q -m "chore: release v${VERSION}"

# ── Gate: unit tests, then a DMG Apple has notarized ──────────────────────────
if [ "$SKIP_CHECKS" = true ]; then
  echo "⚠️  Skipping the unit tests (--skip-checks)."
else
  # The vendored whisper.cpp binary is gitignored and may be absent on a fresh
  # checkout or a machine that has not built SpeakType before.
  bash scripts/fetch-whisper-xcframework.sh

  # Unit tests only. speaktypeUITests needs assistive access the test runner is
  # not granted, so it fails on an otherwise healthy tree — see AGENTS.md.
  echo "🧪 Running unit tests..."
  scripts/signing-session.sh xcodebuild test -project speaktype.xcodeproj -scheme speaktype \
    -destination 'platform=macOS' -only-testing:speaktypeTests >/tmp/speaktype-release-test.log 2>&1 \
    || { grep -E "error:|failed on" /tmp/speaktype-release-test.log | head -20; \
         die "Unit tests failed (full log: /tmp/speaktype-release-test.log)"; }
  echo "✅ Unit tests pass."
fi

# Builds Release, signs, notarizes and staples. Never skipped: the DMG is part
# of the release, and this is the build it ships.
scripts/dmg.sh

# ── Push, PR, merge, tag ──────────────────────────────────────────────────────
git push -q -u origin "$RELEASE_BRANCH"
trap - EXIT

echo "🔀 Opening PR..."
NOTES=$(git log --oneline "v${CURRENT_VERSION}..${BASE_BRANCH}" 2>/dev/null | sed 's/^/- /' || true)
PR_URL=$("$GH" pr create --repo "$REPO" --base "$BASE_BRANCH" --head "$RELEASE_BRANCH" \
  --title "chore: release v${VERSION}" \
  --body "Version bump for **v${VERSION}** (build ${NEXT_BUILD}).

Tag \`v${VERSION}\` is pushed once this merges, pointing at the merge commit on \`${BASE_BRANCH}\`.

## Since v${CURRENT_VERSION}

${NOTES:-_No commits found since the previous tag._}")
echo "   ${PR_URL}"

echo "⏳ Merging..."
for attempt in 1 2 3 4 5; do
  if "$GH" pr merge "$PR_URL" --repo "$REPO" --merge --delete-branch >/dev/null 2>&1; then
    break
  fi
  [ "$attempt" -lt 5 ] || die "Could not merge ${PR_URL}. The branch and bump commit are pushed; merge it by hand, then from ${BASE_BRANCH}: git tag v${VERSION} && git push origin v${VERSION} && make release-dmg VERSION=${VERSION}"
  sleep 5
done

git checkout -q "$BASE_BRANCH"
git pull -q --ff-only
git branch -q -D "$RELEASE_BRANCH" 2>/dev/null || true

# Tag the merge commit, so tags sit on main rather than on a deleted branch.
git tag "v${VERSION}"
git push -q origin "v${VERSION}"

# ── Attach the DMG ────────────────────────────────────────────────────────────
scripts/publish-release.sh "$VERSION" \
  || die "v${VERSION} is tagged and pushed, but its DMG is not on GitHub. Finish with: make release-dmg VERSION=${VERSION}"

echo ""
echo "🎉 v${VERSION} released"
echo "   tag    : $(git rev-parse --short HEAD) on ${BASE_BRANCH}"
echo "   dmg    : https://github.com/${REPO}/releases/tag/v${VERSION}"
echo "   compare: https://github.com/${REPO}/compare/v${CURRENT_VERSION}...v${VERSION}"
