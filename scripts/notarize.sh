#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT/build"
SAVER_BUNDLE="$BUILD_DIR/TokyoNightDither.saver"
PREVIEW_APP="$BUILD_DIR/TokyoNightPreview.app"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

PROFILE="${NOTARY_PROFILE:-tokyo-night-notary}"
IDENTITY="${DEVELOPER_ID_IDENTITY:-}"

if [ -z "$IDENTITY" ]; then
    IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application:/ { print $2; exit }')"
fi

if [ -z "$IDENTITY" ]; then
    echo "Error: No 'Developer ID Application' certificate found in Keychain." >&2
    echo "Create one in Xcode -> Settings -> Accounts -> Manage Certificates -> '+' -> Developer ID Application." >&2
    exit 1
fi

echo "==> Using signing identity:"
echo "    $IDENTITY"

if [ ! -d "$SAVER_BUNDLE" ] || [ ! -d "$PREVIEW_APP" ]; then
    echo "==> Building Universal bundles first..."
    "$ROOT/scripts/build.sh"
fi

sign_and_notarize() {
    local bundle="$1"
    local zip_path="$2"
    local name
    name="$(basename "$bundle")"

    echo ""
    echo "==> Signing $name with hardened runtime & secure timestamp..."
    codesign --force --deep --options runtime --timestamp --sign "$IDENTITY" "$bundle"
    codesign --verify --deep --strict --verbose=2 "$bundle"

    echo "==> Zipping $name for Apple notarization..."
    rm -f "$zip_path"
    ditto -c -k --sequesterRsrc --keepParent "$bundle" "$zip_path"

    echo "==> Submitting $name to Apple Notary Service (profile: $PROFILE)..."
    xcrun notarytool submit "$zip_path" --keychain-profile "$PROFILE" --wait

    echo "==> Stapling notarization ticket to $name..."
    xcrun stapler staple "$bundle"
    xcrun stapler validate "$bundle"

    echo "==> Re-packaging stapled $name into $(basename "$zip_path")..."
    rm -f "$zip_path"
    ditto -c -k --sequesterRsrc --keepParent "$bundle" "$zip_path"
}

sign_and_notarize "$SAVER_BUNDLE" "$BUILD_DIR/TokyoNightDither.saver.zip"
sign_and_notarize "$PREVIEW_APP" "$BUILD_DIR/TokyoNightPreview.app.zip"

echo ""
echo "==> Verifying Gatekeeper acceptance..."
# .saver is a plugin bundle (not an app), so assess it as a signed "open" document
spctl --assess --type open --context context:primary-signature --verbose=4 "$SAVER_BUNDLE"
spctl --assess --type execute --verbose=4 "$PREVIEW_APP"

echo ""
echo "Notarization complete! Ready to upload to GitHub Releases:"
echo "  $BUILD_DIR/TokyoNightDither.saver.zip ($(du -sh "$BUILD_DIR/TokyoNightDither.saver.zip" | awk '{print $1}'))"
echo "  $BUILD_DIR/TokyoNightPreview.app.zip ($(du -sh "$BUILD_DIR/TokyoNightPreview.app.zip" | awk '{print $1}'))"
