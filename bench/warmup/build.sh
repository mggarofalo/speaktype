#!/bin/bash
# Builds bench/warmup/warmbench against the vendored whisper.xcframework.
# The embedded Info.plist gives the binary its own bundle id, so Metal keeps its
# shader caches in $(getconf DARWIN_USER_CACHE_DIR)/dev.speaktype.warmbench and
# they can be deleted to reproduce a first-ever launch.
set -euo pipefail
cd "$(dirname "$0")/../.."
FW="${WHISPER_FW:-$PWD/Vendor/WhisperCPP/whisper.xcframework/macos-arm64_x86_64}"
OUT="${OUT:-bench/warmup/warmbench}"
swiftc -O -F "$FW" -framework whisper -Xlinker -rpath -Xlinker "$FW" \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker bench/warmup/Info.plist \
  bench/warmup/main.swift -o "$OUT"
