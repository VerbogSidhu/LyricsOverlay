#!/bin/bash
# Builds "Lyrics Overlay.app" into ./build and signs it.
# Usage: ./build-app.sh            (ad-hoc signature)
#        SIGN_ID="Apple Development: Your Name (TEAMID)" ./build-app.sh
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

rm -rf "build/Lyrics Overlay.app"
mkdir -p "build/Lyrics Overlay.app/Contents/MacOS" "build/Lyrics Overlay.app/Contents/Resources"
cp "$BIN_DIR/LyricsOverlay" "build/Lyrics Overlay.app/Contents/MacOS/LyricsOverlay"
cp Support/Info.plist "build/Lyrics Overlay.app/Contents/Info.plist"

codesign --force --options runtime \
  --entitlements Support/LyricsOverlay.entitlements \
  --sign "${SIGN_ID:--}" \
  "build/Lyrics Overlay.app"

echo "Built: $(pwd)/build/Lyrics Overlay.app"
