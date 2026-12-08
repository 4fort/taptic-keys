#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="TapticKeys"
APP_BUNDLE="$ROOT_DIR/build/${APP_NAME}.app"
DMG_NAME="${APP_NAME}.dmg"
FINAL_DMG="$ROOT_DIR/build/${DMG_NAME}"
VOLUME_NAME="$APP_NAME"

BUILD_UNIVERSAL=1
for arg in "$@"; do
    case "$arg" in
        --host-only)
            BUILD_UNIVERSAL=0
            ;;
        -h|--help)
            echo "Usage: $0 [--host-only]"
            echo "  --host-only  Package host architecture only instead of universal (arm64 + x86_64)"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

# 1. Build the release .app bundle (universal by default for backwards compatibility)
if [ "$BUILD_UNIVERSAL" -eq 1 ]; then
    "$ROOT_DIR/scripts/build_app.sh" --universal
else
    "$ROOT_DIR/scripts/build_app.sh"
fi

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null || echo "")"
DISPLAY_VERSION=""
if [ -n "$VERSION" ]; then
    DISPLAY_VERSION="v${VERSION}"
fi

# 2. Prepare clean temporary workspace
WORK_DIR="$(mktemp -d -t taptickeys-dmg.XXXXXX)"
STAGING_DIR="$WORK_DIR/staging"
RW_DMG="$WORK_DIR/${APP_NAME}-rw.dmg"
MOUNT_POINT="/Volumes/${VOLUME_NAME}"

cleanup() {
    if [ -d "$MOUNT_POINT" ]; then
        hdiutil detach "$MOUNT_POINT" -quiet -force >/dev/null 2>&1 || true
    fi
    rm -rf "$WORK_DIR"
}
trap cleanup EXIT

# Detach any previously mounted volume with the same name
if [ -d "$MOUNT_POINT" ]; then
    hdiutil detach "$MOUNT_POINT" -quiet -force >/dev/null 2>&1 || true
fi

mkdir -p "$STAGING_DIR/.background"

# 3. Copy app bundle + /Applications drop target symlink
ditto "$APP_BUNDLE" "$STAGING_DIR/${APP_NAME}.app"
ln -s /Applications "$STAGING_DIR/Applications"

# 4. Generate Retina-ready multi-resolution TIFF Finder background
BG_1X="$WORK_DIR/bg@1x.png"
BG_2X="$WORK_DIR/bg@2x.png"
BG_TIFF="$STAGING_DIR/.background/background.tiff"

swift "$ROOT_DIR/scripts/generate_dmg_background.swift" "$BG_1X" "$BG_2X" "$DISPLAY_VERSION"
tiffutil -cathidpicheck "$BG_1X" "$BG_2X" -out "$BG_TIFF" >/dev/null

# 5. Create temporary read-write DMG with comfortable headroom for .DS_Store & icon metadata
hdiutil create \
    -volname "$VOLUME_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDRW \
    -fs HFS+ \
    -size 40m \
    "$RW_DMG" >/dev/null

# 6. Mount read-write DMG and apply minimal drag-and-drop Finder window layout
ATTACH_OUTPUT="$(hdiutil attach -readwrite -noverify "$RW_DMG")"
DEVICE="$(echo "$ATTACH_OUTPUT" | awk '/^\/dev\// {print $1; exit}')"

# Wait briefly for mount point to appear
for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -d "$MOUNT_POINT" ] && break
    sleep 0.3
done

# Apply custom volume icon from the app bundle if available
if [ -f "$APP_BUNDLE/Contents/Resources/AppIcon.icns" ]; then
    cp "$APP_BUNDLE/Contents/Resources/AppIcon.icns" "$MOUNT_POINT/.VolumeIcon.icns"
    if command -v SetFile >/dev/null 2>&1; then
        SetFile -a C "$MOUNT_POINT" || true
    fi
fi

# Style the Finder window (bounded by a 15s timeout so headless builds never hang)
if osascript <<EOF
with timeout of 15 seconds
    tell application "Finder"
        tell disk "${VOLUME_NAME}"
            open
            delay 0.5
            set current view of container window to icon view
            set toolbar visible of container window to false
            set statusbar visible of container window to false
            set the bounds of container window to {180, 140, 840, 540}
            set viewOptions to the icon view options of container window
            set arrangement of viewOptions to not arranged
            set icon size of viewOptions to 104
            set text size of viewOptions to 13
            set background picture of viewOptions to (POSIX file "${MOUNT_POINT}/.background/background.tiff" as alias)
            set position of item "${APP_NAME}.app" of container window to {185, 195}
            set position of item "Applications" of container window to {475, 195}
            close
            open
            update without registering applications
            delay 1
            close
        end tell
    end tell
end timeout
EOF
then
    echo "Applied drag-and-drop Finder window layout."
else
    echo "Note: Finder layout automation was skipped (Finder UI unavailable or Automation permission not granted)."
fi

# Ensure Spotlight doesn't create noisy index files inside the DMG
rm -rf "$MOUNT_POINT/.fseventsd" "$MOUNT_POINT/.Trashes" 2>/dev/null || true
sync
sleep 0.8

hdiutil detach "$DEVICE" -quiet

# 7. Convert to compressed read-only UDZO image
rm -f "$FINAL_DMG"
hdiutil convert "$RW_DMG" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -ov \
    -o "$FINAL_DMG" >/dev/null

DMG_SIZE="$(du -h "$FINAL_DMG" | awk '{print $1}')"
DMG_SHA256="$(shasum -a 256 "$FINAL_DMG" | awk '{print $1}')"

echo ""
echo "Built $FINAL_DMG (${DMG_SIZE})"
echo "SHA-256: $DMG_SHA256"
