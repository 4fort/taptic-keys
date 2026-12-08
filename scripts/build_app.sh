#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

UNIVERSAL=0
for arg in "$@"; do
    case "$arg" in
        --universal)
            UNIVERSAL=1
            ;;
        -h|--help)
            echo "Usage: $0 [--universal]"
            echo "  --universal  Build a universal (arm64 + x86_64) app bundle"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

SDK_VERSION="$(xcrun --show-sdk-version)"
BUILD_ARGS=(-c release)
if [ "$UNIVERSAL" -eq 1 ]; then
    BUILD_ARGS+=(--arch arm64 --arch x86_64)
fi

swift build "${BUILD_ARGS[@]}"
BIN_DIR="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)"

APP_DIR="$ROOT_DIR/build/TapticKeys.app"
HELPER_APP="$APP_DIR/Contents/Helpers/TapticKeysSettings.app"
rm -rf "$APP_DIR"
mkdir -p \
    "$APP_DIR/Contents/MacOS" \
    "$APP_DIR/Contents/Resources" \
    "$HELPER_APP/Contents/MacOS" \
    "$HELPER_APP/Contents/Resources"

cp "$BIN_DIR/TapticKeys" "$APP_DIR/Contents/MacOS/TapticKeys"
cp "$BIN_DIR/TapticKeysSettings" "$HELPER_APP/Contents/MacOS/TapticKeysSettings"

# SwiftPM sets Mach-O sdk == minos (13.0), which forces macOS 26+ into legacy window chrome.
# Stamp the host SDK version on both binaries while keeping minos 13.0 for backwards compatibility.
xcrun vtool -set-build-version macos 13.0 "$SDK_VERSION" -replace \
    -output "$APP_DIR/Contents/MacOS/TapticKeys" "$APP_DIR/Contents/MacOS/TapticKeys"
xcrun vtool -set-build-version macos 13.0 "$SDK_VERSION" -replace \
    -output "$HELPER_APP/Contents/MacOS/TapticKeysSettings" "$HELPER_APP/Contents/MacOS/TapticKeysSettings"

cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT_DIR/Resources/SettingsInfo.plist" "$HELPER_APP/Contents/Info.plist"

if [ -d "$ROOT_DIR/Resources/AppIcon.icon" ]; then
    PARTIAL_PLIST="$(mktemp -t taptickeys-icon.XXXXXX.plist)"
    xcrun actool "$ROOT_DIR/Resources/AppIcon.icon" \
        --compile "$APP_DIR/Contents/Resources" \
        --app-icon AppIcon \
        --platform macosx \
        --minimum-deployment-target 13.0 \
        --enable-on-demand-resources NO \
        --output-partial-info-plist "$PARTIAL_PLIST" >/dev/null
    rm -f "$PARTIAL_PLIST"
elif [ -f "$ROOT_DIR/Resources/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

# Mirror compiled app icon assets into the Settings helper bundle so macOS displays the AppIcon
# for the Settings window in Mission Control, window switchers, and Activity Monitor.
for icon_asset in AppIcon.icns Assets.car; do
    if [ -f "$APP_DIR/Contents/Resources/$icon_asset" ]; then
        cp "$APP_DIR/Contents/Resources/$icon_asset" "$HELPER_APP/Contents/Resources/$icon_asset"
    fi
done

# Ad-hoc sign the helper bundle first, then the main bundle so TCC permissions bind cleanly.
codesign --force --sign - "$HELPER_APP"
codesign --force --deep --sign - "$APP_DIR"

# Refresh LaunchServices so Finder, Dock, and window switchers pick up updated app icons immediately.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_DIR"

if [ "$UNIVERSAL" -eq 1 ]; then
    echo "Built universal $APP_DIR (arm64 + x86_64)"
else
    echo "Built $APP_DIR"
fi
