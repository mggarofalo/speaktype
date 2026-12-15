#!/bin/bash
# build-release.sh — the one Release build every consumer uses.
#
# Usage:
#   scripts/build-release.sh             # build; prints xcodebuild's output
#   scripts/build-release.sh --app-path  # print where the built app lands, build nothing
#
# The build goes to a repository-local DerivedData directory, so `make install`,
# `make release` and the DMG all take the same product instead of guessing among
# Xcode's caches.

set -euo pipefail

cd "$(dirname "$0")/.."

DERIVED_DATA_PATH="$PWD/build/release-derived"
APP_PATH="$DERIVED_DATA_PATH/Build/Products/Release/speaktype.app"

if [ "${1:-}" = "--app-path" ]; then
  echo "$APP_PATH"
  exit 0
fi

# The vendored whisper.cpp binary is gitignored and may be absent on a fresh
# checkout. The script is a no-op when it is already there.
bash scripts/fetch-whisper-xcframework.sh

scripts/signing-session.sh xcodebuild -project speaktype.xcodeproj -scheme speaktype \
  -configuration Release -derivedDataPath "$DERIVED_DATA_PATH" build
