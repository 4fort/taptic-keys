#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

SDK_VERSION="$(xcrun --show-sdk-version)"
swift build -c release

APP_DIR="$ROOT_DIR/build/TapticKeys.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$ROOT_DIR/.build/release/TapticKeys" "$APP_DIR/Contents/MacOS/TapticKeys"
# SwiftPM sets Mach-O sdk == minos (13.0), which forces macOS 26+ into legacy window chrome.
# Stamp the host SDK version while keeping minos 13.0 for backwards compatibility.
xcrun vtool -set-build-version macos 13.0 "$SDK_VERSION" -replace -output "$APP_DIR/Contents/MacOS/TapticKeys" "$APP_DIR/Contents/MacOS/TapticKeys"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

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

# Ad-hoc sign so macOS Accessibility permissions bind to a stable bundle signature.
codesign --force --deep --sign - "$APP_DIR"

# Refresh LaunchServices so Finder and Dock pick up updated app icons immediately.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_DIR"

echo "Built $APP_DIR"
