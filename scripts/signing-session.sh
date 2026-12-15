#!/bin/bash
# signing-session.sh — run xcodebuild or codesign where the Developer ID
# identity can be reached.
#
# Usage:
#   scripts/signing-session.sh xcodebuild ARGS…
#   scripts/signing-session.sh codesign ARGS…
#
# On a Mac where you are logged in, the identity sits in the login keychain and
# this is a plain pass-through.
#
# On the headless Mac mini, agent and SSH-less shells run in launchd's System
# session, where codesign cannot use a real Apple identity at all. There the
# `build-signing` tool runs the command in the user's Background session with a
# dedicated keychain, and the tool being run has to be told which keychain:
# xcodebuild through OTHER_CODE_SIGN_FLAGS, codesign through --keychain. The same
# session is also the only one from which `xcodebuild test` can reach the test
# runner, so the unit tests go through here too.

set -euo pipefail

TOOL="${1:-}"
[ "$#" -gt 0 ] && shift
case "$TOOL" in
  xcodebuild|codesign) ;;
  *) echo "usage: $0 xcodebuild|codesign ARGS…" >&2; exit 2 ;;
esac

if ! command -v build-signing >/dev/null 2>&1; then
  exec "$TOOL" "$@"
fi

KEYCHAIN="$(build-signing keychain)"

# That session's umask is 077, which would build an app only its owner can
# read. Carry this shell's umask across.
IN_SESSION=(build-signing run -- /bin/sh -c 'umask "$0"; exec "$@"' "$(umask)")

if [ "$TOOL" = xcodebuild ]; then
  # $(inherited) keeps the project's own flags (Release adds --timestamp).
  exec "${IN_SESSION[@]}" xcodebuild "$@" \
    "OTHER_CODE_SIGN_FLAGS=\$(inherited) --keychain $KEYCHAIN"
fi
exec "${IN_SESSION[@]}" codesign --keychain "$KEYCHAIN" "$@"
