#!/usr/bin/env bash
set -euo pipefail

DMG_URL="${TAPTICKEYS_DMG_URL:-https://github.com/4fort/taptic-keys/releases/latest/download/TapticKeys.dmg}"
APP_NAME="TapticKeys.app"
DEST_DIR="/Applications"
DEST_APP="${DEST_DIR}/${APP_NAME}"

WORK_DIR="$(mktemp -d -t taptickeys-install.XXXXXX)"
DMG_FILE="${WORK_DIR}/TapticKeys.dmg"
MOUNT_DIR="${WORK_DIR}/mount"

cleanup() {
    if [ -d "$MOUNT_DIR" ]; then
        hdiutil detach "$MOUNT_DIR" -quiet -force >/dev/null 2>&1 || true
    fi
    rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "$MOUNT_DIR"

echo "Downloading latest TapticKeys.dmg..."
curl -fL --progress-bar "$DMG_URL" -o "$DMG_FILE"

echo "Mounting installer image..."
hdiutil attach "$DMG_FILE" -mountpoint "$MOUNT_DIR" -nobrowse -readonly -quiet

if [ ! -d "${MOUNT_DIR}/${APP_NAME}" ]; then
    echo "Error: ${APP_NAME} not found inside downloaded DMG." >&2
    exit 1
fi

# Quit running instances cleanly before replacing the app bundle
osascript -e 'tell application "TapticKeys" to quit' >/dev/null 2>&1 || true
pkill -x TapticKeysSettings >/dev/null 2>&1 || true
sleep 0.4

echo "Installing to ${DEST_APP}..."
rm -rf "$DEST_APP"
ditto "${MOUNT_DIR}/${APP_NAME}" "$DEST_APP"

# Ensure no quarantine attribute is attached to the installed bundle
xattr -cr "$DEST_APP" >/dev/null 2>&1 || true

hdiutil detach "$MOUNT_DIR" -quiet || true

echo ""
echo "Installed ${DEST_APP}."
echo "Opening TapticKeys — grant Accessibility permission when prompted."
open "$DEST_APP"
