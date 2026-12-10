#!/usr/bin/env bash
set -euo pipefail

REPO="dmoksh/tokyo-night-dither"
ASSET="TokyoNightDither.saver.zip"
URL="https://github.com/${REPO}/releases/latest/download/${ASSET}"
DEST_DIR="$HOME/Library/Screen Savers"
DEST="$DEST_DIR/TokyoNightDither.saver"
TMP_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "==> Downloading Tokyo Night Dither (Universal macOS binary)..."
curl -fL "$URL" -o "$TMP_DIR/$ASSET"

echo "==> Extracting TokyoNightDither.saver..."
ditto -xk "$TMP_DIR/$ASSET" "$TMP_DIR/extracted"

mkdir -p "$DEST_DIR"
rm -rf "$DEST"
cp -R "$TMP_DIR/extracted/TokyoNightDither.saver" "$DEST"

echo "==> Clearing macOS download quarantine attribute..."
/usr/bin/xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

echo "==> Refreshing macOS screen saver host..."
killall legacyScreenSaver 2>/dev/null || true

echo ""
echo "Installed Tokyo Night Dither to:"
echo "  $DEST"
echo ""
echo "Opening System Settings -> Screen Saver..."
open "x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension" 2>/dev/null || true
