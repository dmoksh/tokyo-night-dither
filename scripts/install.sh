#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/build/TokyoNightDither.saver"
DEST_DIR="$HOME/Library/Screen Savers"
DEST="$DEST_DIR/TokyoNightDither.saver"

if [ ! -d "$SRC" ]; then
    echo "Screensaver bundle not found — building first..."
    "$ROOT/scripts/build.sh"
fi

mkdir -p "$DEST_DIR"
rm -rf "$DEST"
cp -R "$SRC" "$DEST"

# Refresh macOS screensaver host so System Settings picks up the latest build
killall legacyScreenSaver 2>/dev/null || true

echo "Installed to: $DEST"
echo "Open System Settings → Screen Saver → Other → Tokyo Night Dither"
