#!/bin/bash
# dmg.sh — build the Release app and turn it into a signed, notarized, stapled
# disk image: dist/SpeakType-<version>.dmg.
#
# Usage:
#   ./scripts/dmg.sh              # build the DMG from the current checkout
#   ./scripts/dmg.sh --preflight  # only check that signing and notarization can work
#
# It does no git work and uploads nothing; scripts/publish-release.sh attaches
# the result to a GitHub Release. Beside the DMG it writes a `.tree` file naming
# the git tree it was built from, which is how the publish step knows whether a
# DMG really is the code a tag names. A build from a checkout with uncommitted
# changes gets no `.tree` file and so can never be published.
#
# Notarization needs an App Store Connect API key, kept outside the repository
# in ~/.config/speaktype-release/notary.env:
#   NOTARY_KEY_PATH=/absolute/path/to/AuthKey_XXXXXXXXXX.p8
#   NOTARY_KEY_ID=XXXXXXXXXX
#   NOTARY_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx

set -euo pipefail

cd "$(dirname "$0")/.."

TEAM_ID="649367BDD4"
SIGN_IDENTITY="Developer ID Application"
NOTARY_CONFIG="$HOME/.config/speaktype-release/notary.env"

die() { echo "❌ $1" >&2; exit 1; }

MODE=build
case "${1:-}" in
  "") ;;
  --preflight) MODE=preflight ;;
  -h|--help) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) die "Unknown argument: $1" ;;
esac

# ── Preflight ─────────────────────────────────────────────────────────────────
# Everything here can be known before a release starts, so `make release` runs
# it before it changes anything.
[ -f "$NOTARY_CONFIG" ] || die "Missing $NOTARY_CONFIG (see the top of scripts/dmg.sh)."
# shellcheck disable=SC1090
. "$NOTARY_CONFIG"
[ -n "${NOTARY_KEY_PATH:-}" ] && [ -n "${NOTARY_KEY_ID:-}" ] && [ -n "${NOTARY_ISSUER_ID:-}" ] \
  || die "$NOTARY_CONFIG must set NOTARY_KEY_PATH, NOTARY_KEY_ID and NOTARY_ISSUER_ID."
[ -r "$NOTARY_KEY_PATH" ] || die "Cannot read the notary key at NOTARY_KEY_PATH."
NOTARY_AUTH=(--key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")

xcrun notarytool history "${NOTARY_AUTH[@]}" >/dev/null 2>&1 \
  || die "Apple rejected the notary key (xcrun notarytool history failed)."

# Sign a scratch file: the only check that proves this shell can really use the
# identity, which listing the keychain does not.
PROBE="$(mktemp -t speaktype-sign-probe)"
cp /usr/bin/true "$PROBE"
if ! scripts/signing-session.sh codesign --force --sign "$SIGN_IDENTITY" "$PROBE" >/dev/null 2>&1; then
  rm -f "$PROBE"
  die "Cannot sign with \"$SIGN_IDENTITY\". Is the Developer ID identity in the signing keychain?"
fi
rm -f "$PROBE"

if [ "$MODE" = preflight ]; then
  echo "✅ Signing identity and notary key are ready."
  exit 0
fi

# ── Build ─────────────────────────────────────────────────────────────────────
APP_PATH="$(scripts/build-release.sh --app-path)"
BUILD_LOG="/tmp/speaktype-release-build.log"

echo "🔨 Building Release..."
scripts/build-release.sh >"$BUILD_LOG" 2>&1 \
  || { grep -E "error:" "$BUILD_LOG" | head -20; die "Release build failed (full log: $BUILD_LOG)"; }

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")"

# ── Check the app is something Apple will notarize ────────────────────────────
# Each of these is a reason notarization is refused, and each is cheaper to
# catch here than after the upload to Apple.
echo "🔏 Checking the signature..."
codesign --verify --deep --strict "$APP_PATH" || die "The app's signature does not verify."
SIGNATURE="$(codesign -dvv "$APP_PATH" 2>&1)"
grep -q "^TeamIdentifier=${TEAM_ID}$" <<<"$SIGNATURE" || die "The app is not signed by team ${TEAM_ID}."
grep -q "^Authority=Developer ID Application" <<<"$SIGNATURE" || die "The app is not signed with a Developer ID."
grep -qE "flags=.*runtime" <<<"$SIGNATURE" || die "The app is not built with the hardened runtime."
grep -q "^Timestamp=" <<<"$SIGNATURE" || die "The app's signature has no secure timestamp."
if codesign -d --entitlements - "$APP_PATH" 2>/dev/null | grep -q "get-task-allow"; then
  die "The app carries the get-task-allow entitlement."
fi

# ── Disk image ────────────────────────────────────────────────────────────────
DMG_PATH="$PWD/dist/SpeakType-${VERSION}.dmg"
STAGING="$(mktemp -d -t speaktype-dmg)"
trap 'rm -rf "$STAGING"' EXIT

echo "💿 Creating $(basename "$DMG_PATH")..."
mkdir -p dist
rm -f "$DMG_PATH" "${DMG_PATH}.tree"
ditto "$APP_PATH" "$STAGING/speaktype.app"
# Whatever umask the build ran under, ship an app every user of the Mac can
# open. Permission bits are not part of the signature.
chmod -R u+rwX,go+rX,go-w "$STAGING/speaktype.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create -quiet -volname "SpeakType" -srcfolder "$STAGING" -format UDZO -ov "$DMG_PATH"
scripts/signing-session.sh codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG_PATH"

# ── Notarize and staple ───────────────────────────────────────────────────────
echo "📨 Notarizing (usually a few minutes)..."
NOTARY_LOG="/tmp/speaktype-release-notary.log"
xcrun notarytool submit "$DMG_PATH" "${NOTARY_AUTH[@]}" --wait >"$NOTARY_LOG" 2>&1 || true
if ! grep -q "status: Accepted" "$NOTARY_LOG"; then
  SUBMISSION_ID="$(awk '/^ *id:/ { print $2; exit }' "$NOTARY_LOG")"
  if [ -n "$SUBMISSION_ID" ]; then
    xcrun notarytool log "$SUBMISSION_ID" "${NOTARY_AUTH[@]}" >>"$NOTARY_LOG" 2>&1 || true
  fi
  tail -40 "$NOTARY_LOG" >&2
  die "Notarization was not accepted (full log: $NOTARY_LOG)"
fi

xcrun stapler staple -q "$DMG_PATH" || die "Could not staple the notarization ticket."
xcrun stapler validate -q "$DMG_PATH" || die "The stapled ticket does not validate."
spctl -a -t open --context context:primary-signature "$DMG_PATH" \
  || die "Gatekeeper does not accept the DMG."

# ── Record what this DMG was built from ───────────────────────────────────────
if git diff-index --quiet HEAD --; then
  git rev-parse 'HEAD^{tree}' >"${DMG_PATH}.tree"
else
  echo "⚠️  Built with uncommitted changes: this DMG cannot be published."
fi

echo "✅ Notarized and stapled: $DMG_PATH"
