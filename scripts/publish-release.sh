#!/bin/bash
# publish-release.sh — attach the notarized DMG to the GitHub Release for a tag.
#
# Usage:
#   ./scripts/publish-release.sh 1.2.3
#
# `make release` runs this last, once the tag is pushed. It is also how to
# finish a release whose tag exists but whose DMG never reached GitHub:
#
#   git checkout v1.2.3 && make release-dmg VERSION=1.2.3
#
# It uploads dist/SpeakType-<version>.dmg when that DMG was built from exactly
# the tree the tag names (scripts/dmg.sh records the tree beside it). Otherwise
# it builds and notarizes a new one, which needs the tag's code checked out.
# Running it again is always safe: an asset that is already there is replaced.
# It never creates or moves a tag.

set -euo pipefail

cd "$(dirname "$0")/.."

REPO="mggarofalo/speaktype"

die() { echo "❌ $1" >&2; exit 1; }

VERSION="${1:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Give the version to publish, e.g. 1.2.3."
TAG="v${VERSION}"

GH="$(command -v gh || true)"
[ -n "$GH" ] || [ ! -x /opt/homebrew/bin/gh ] || GH=/opt/homebrew/bin/gh
[ -n "$GH" ] || die "gh is required (brew install gh)."

TAG_TREE="$(git rev-parse -q --verify "${TAG}^{tree}" || true)"
[ -n "$TAG_TREE" ] || die "Tag ${TAG} does not exist here (git fetch --tags?)."
git ls-remote --exit-code --tags origin "$TAG" >/dev/null 2>&1 \
  || die "Tag ${TAG} is not on origin. Push it first: git push origin ${TAG}"

DMG_PATH="dist/SpeakType-${VERSION}.dmg"

dmg_is_the_tag() {
  [ -f "$DMG_PATH" ] && [ -f "${DMG_PATH}.tree" ] \
    && [ "$(cat "${DMG_PATH}.tree")" = "$TAG_TREE" ] \
    && xcrun stapler validate -q "$DMG_PATH"
}

if ! dmg_is_the_tag; then
  echo "ℹ️  No notarized DMG built from ${TAG} in dist/; building one."
  [ "$(git rev-parse 'HEAD^{tree}')" = "$TAG_TREE" ] && git diff-index --quiet HEAD -- \
    || die "The checkout is not ${TAG}. Run: git checkout ${TAG} && make release-dmg VERSION=${VERSION}"
  scripts/dmg.sh
  dmg_is_the_tag || die "The build did not produce ${DMG_PATH} for ${TAG}."
fi

echo "🚀 Uploading $(basename "$DMG_PATH") to the GitHub Release for ${TAG}..."
if "$GH" release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  "$GH" release upload "$TAG" "$DMG_PATH" --repo "$REPO" --clobber
  # An earlier run that died mid-upload leaves its release as a draft.
  "$GH" release edit "$TAG" --repo "$REPO" --draft=false >/dev/null
else
  # With an asset attached, gh creates a draft, uploads, and only then
  # publishes, so a failed upload never leaves a public release without a DMG.
  "$GH" release create "$TAG" "$DMG_PATH" --repo "$REPO" --verify-tag \
    --title "SpeakType ${VERSION}" --generate-notes
fi
echo "✅ https://github.com/${REPO}/releases/tag/${TAG}"
