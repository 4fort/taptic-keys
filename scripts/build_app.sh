#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

swift build -c release

APP_DIR="$ROOT_DIR/build/TapticKeys.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$ROOT_DIR/.build/release/TapticKeys" "$APP_DIR/Contents/MacOS/TapticKeys"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

# Ad-hoc sign so macOS Accessibility permissions bind to a stable bundle signature.
codesign --force --deep --sign - "$APP_DIR"

echo "Built $APP_DIR"
