#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT/build"
SAVER_BUNDLE="$BUILD_DIR/TokyoNightDither.saver"
PREVIEW_APP="$BUILD_DIR/TokyoNightPreview.app"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export CLANG_MODULE_CACHE_PATH="$BUILD_DIR/ModuleCache"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
ARCH="$(uname -m)"

rm -rf "$SAVER_BUNDLE" "$PREVIEW_APP"
mkdir -p "$SAVER_BUNDLE/Contents/MacOS" "$SAVER_BUNDLE/Contents/Resources"
mkdir -p "$PREVIEW_APP/Contents/MacOS" "$PREVIEW_APP/Contents/Resources"
mkdir -p "$BUILD_DIR/ModuleCache"

echo "==> Compiling Metal shader..."
if xcrun --sdk macosx metal -c "$ROOT/Screensaver/Shaders/DitherShader.metal" -o "$BUILD_DIR/DitherShader.air" 2>/dev/null; then
    xcrun --sdk macosx metallib "$BUILD_DIR/DitherShader.air" -o "$SAVER_BUNDLE/Contents/Resources/default.metallib"
    cp "$SAVER_BUNDLE/Contents/Resources/default.metallib" "$PREVIEW_APP/Contents/Resources/default.metallib"
    echo "    Compiled default.metallib"
else
    echo "    Note: metal CLI unavailable; bundling DitherShader.metal for runtime Metal compilation"
fi
cp "$ROOT/Screensaver/Shaders/DitherShader.metal" "$SAVER_BUNDLE/Contents/Resources/DitherShader.metal"
cp "$ROOT/Screensaver/Shaders/DitherShader.metal" "$PREVIEW_APP/Contents/Resources/DitherShader.metal"

echo "==> Copying Tokyo night scene assets (Man + Woman packs)..."
for f in "$ROOT"/assets/scenes/man/scene_*.jpg; do
    [ -e "$f" ] || continue
    idx="${f##*scene_}"
    cp "$f" "$SAVER_BUNDLE/Contents/Resources/man_${idx}"
    cp "$f" "$PREVIEW_APP/Contents/Resources/man_${idx}"
done
for f in "$ROOT"/assets/scenes/woman/scene_*.jpg; do
    [ -e "$f" ] || continue
    idx="${f##*scene_}"
    cp "$f" "$SAVER_BUNDLE/Contents/Resources/woman_${idx}"
    cp "$f" "$PREVIEW_APP/Contents/Resources/woman_${idx}"
done

echo "==> Building Universal TokyoNightDither.saver (arm64 + x86_64)..."
build_saver_slice() {
    local arch="$1"
    local out="$2"
    xcrun --sdk macosx swiftc \
        -target "${arch}-apple-macos13.0" \
        -sdk "$SDK_PATH" \
        -module-cache-path "$BUILD_DIR/ModuleCache" \
        -O \
        -parse-as-library \
        -module-name TokyoNightDither \
        -emit-library \
        -Xlinker -bundle \
        -framework Cocoa \
        -framework ScreenSaver \
        -framework Metal \
        -framework MetalKit \
        -framework QuartzCore \
        "$ROOT/Screensaver/ConfigureSheet.swift" \
        "$ROOT/Screensaver/TokyoNightView.swift" \
        -o "$out"
}

build_saver_slice arm64 "$BUILD_DIR/TokyoNightDither-arm64"
build_saver_slice x86_64 "$BUILD_DIR/TokyoNightDither-x86_64"
lipo -create \
    "$BUILD_DIR/TokyoNightDither-arm64" \
    "$BUILD_DIR/TokyoNightDither-x86_64" \
    -output "$SAVER_BUNDLE/Contents/MacOS/TokyoNightDither"
rm -f "$BUILD_DIR/TokyoNightDither-arm64" "$BUILD_DIR/TokyoNightDither-x86_64"

cp "$ROOT/Screensaver/Info.plist" "$SAVER_BUNDLE/Contents/Info.plist"

echo "==> Building Universal TokyoNightPreview.app (arm64 + x86_64)..."
build_preview_slice() {
    local arch="$1"
    local out="$2"
    xcrun --sdk macosx swiftc \
        -target "${arch}-apple-macos13.0" \
        -sdk "$SDK_PATH" \
        -module-cache-path "$BUILD_DIR/ModuleCache" \
        -O \
        -framework Cocoa \
        -framework ScreenSaver \
        -framework Metal \
        -framework MetalKit \
        -framework QuartzCore \
        "$ROOT/Screensaver/ConfigureSheet.swift" \
        "$ROOT/Screensaver/TokyoNightView.swift" \
        "$ROOT/PreviewApp/main.swift" \
        -o "$out"
}

build_preview_slice arm64 "$BUILD_DIR/TokyoNightPreview-arm64"
build_preview_slice x86_64 "$BUILD_DIR/TokyoNightPreview-x86_64"
lipo -create \
    "$BUILD_DIR/TokyoNightPreview-arm64" \
    "$BUILD_DIR/TokyoNightPreview-x86_64" \
    -output "$PREVIEW_APP/Contents/MacOS/TokyoNightPreview"
rm -f "$BUILD_DIR/TokyoNightPreview-arm64" "$BUILD_DIR/TokyoNightPreview-x86_64"

cat > "$PREVIEW_APP/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>TokyoNightPreview</string>
    <key>CFBundleIdentifier</key>
    <string>io.github.dmoksh.TokyoNightPreview</string>
    <key>CFBundleName</key>
    <string>Tokyo Night Preview</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.1</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "==> Ad-hoc code signing Universal bundles..."
codesign --force --deep --sign - "$SAVER_BUNDLE"
codesign --force --deep --sign - "$PREVIEW_APP"

echo "==> Packaging release zips..."
rm -f "$BUILD_DIR/TokyoNightDither.saver.zip" "$BUILD_DIR/TokyoNightPreview.app.zip"
ditto -c -k --sequesterRsrc --keepParent "$SAVER_BUNDLE" "$BUILD_DIR/TokyoNightDither.saver.zip"
ditto -c -k --sequesterRsrc --keepParent "$PREVIEW_APP" "$BUILD_DIR/TokyoNightPreview.app.zip"

echo ""
echo "Build complete (Universal: $(lipo -archs "$SAVER_BUNDLE/Contents/MacOS/TokyoNightDither"))!"
echo "  Screensaver: $SAVER_BUNDLE ($(du -sh "$SAVER_BUNDLE" | awk '{print $1}'))"
echo "  Preview App: $PREVIEW_APP ($(du -sh "$PREVIEW_APP" | awk '{print $1}'))"
echo "  Release Zip: $BUILD_DIR/TokyoNightDither.saver.zip ($(du -sh "$BUILD_DIR/TokyoNightDither.saver.zip" | awk '{print $1}'))"
echo "  Preview Zip: $BUILD_DIR/TokyoNightPreview.app.zip ($(du -sh "$BUILD_DIR/TokyoNightPreview.app.zip" | awk '{print $1}'))"
