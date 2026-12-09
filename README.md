<p align="center">
  <img src="assets/logo.png" alt="TapticKeys logo" width="96" />
</p>

<h1 align="center">TapticKeys</h1>

<p align="center">
  A lightweight macOS menu-bar utility written in pure <strong>Swift + AppKit</strong> that triggers your MacBook’s Force Touch trackpad Taptic Engine on keystrokes for a tactile, mechanical-style click feel.
</p>

## Features

- **Minimal footprint:** Pure AppKit (`NSStatusBar` / `NSMenu`, no WebView); the SwiftUI Settings window runs lazily in a separate on-demand helper process only when opened.
- **Low-latency keystroke listener:** Uses a passive `.listenOnly` `CGEventTap` so typing is never blocked or delayed, and filters out key-repeat events.
- **Feel Profiles:** `Whisper`, `Pebble`, `Velvet`, `Spark`, `Obsidian`, `Anvil`, and `Custom`, paired with 4 global **Strength** levels (`Soft`, `Medium`, `Firm`, `Max`).
- **Native Config UI (`Settings…` / `⌘,`):**
  - Per-event actuation ID pickers (`1, 2, 3, 4, 5, 6, 15, 16`) with **Test** buttons
  - Optional heavier pulse for `Space`, `Return`, `Tab`, `Delete`, `Escape`, and modifiers
  - Optional **Trigger on Key Up**
  - Flexible **Menu Bar** modes (`Direct`, `Menu`, or `Hidden`)
  - **Launch at Login** (`SMAppService.mainApp`)

## Requirements

- macOS 13.0 (Ventura) or later (Universal binary: Apple Silicon & Intel)
- A Mac with a Force Touch trackpad (MacBook Pro/Air or external Magic Trackpad)

## Download & Install

### Quick Install (Terminal — no Gatekeeper prompt)

Downloads the latest release `.dmg`, installs `TapticKeys.app` into `/Applications`, and opens it without the browser quarantine flag:

```zsh
curl -fsSL https://raw.githubusercontent.com/4fort/taptic-keys/main/scripts/install.sh | zsh
```

### Direct `.dmg` Download

1. Download **`TapticKeys.dmg`** from [GitHub Releases](https://github.com/4fort/taptic-keys/releases/latest/download/TapticKeys.dmg).
2. Open the `.dmg` and drag **TapticKeys.app** into **Applications**.
3. **First launch (unsigned open-source app):** Because TapticKeys is free and open source without a paid Apple Developer ID, macOS Gatekeeper will show a *"Not Opened"* dialog the first time you open it:
   - Click **Done** (not *Move to Trash*), then open **System Settings → Privacy & Security** and click **Open Anyway**, **or**
   - Clear the quarantine flag in Terminal:
     ```zsh
     xattr -cr /Applications/TapticKeys.app
     ```
4. Grant **Accessibility** permission in **System Settings → Privacy & Security → Accessibility** so `TapticKeys` can passively observe global keystrokes.

## Update

TapticKeys intentionally makes **zero network calls** and has no background auto-updater. To update to the latest release (all saved settings in `com.local.TapticKeys` are preserved):

- **Terminal (recommended):** Re-run the install script — it downloads the latest release, quits any running instance, replaces `/Applications/TapticKeys.app`, clears quarantine, and relaunches:
  ```zsh
  curl -fsSL https://raw.githubusercontent.com/4fort/taptic-keys/main/scripts/install.sh | zsh
  ```
- **Direct `.dmg`:** Quit TapticKeys, download the latest **`TapticKeys.dmg`** from [GitHub Releases](https://github.com/4fort/taptic-keys/releases/latest), drag **TapticKeys.app** into **Applications**, and choose **Replace**.

## Build from Source

Requires the Swift toolchain / Xcode Command Line Tools:

```zsh
# Build for current Mac architecture
./scripts/build_app.sh
open build/TapticKeys.app

# Build universal binary (Apple Silicon + Intel)
./scripts/build_app.sh --universal

# Package drag-and-drop universal DMG installer
./scripts/build_dmg.sh

# Build universal DMG and publish a GitHub Release
./scripts/release.sh 0.1.0
```

## Uninstall

TapticKeys doesn’t install any background LaunchAgents or daemons — only `/Applications/TapticKeys.app` and one preferences domain (`com.local.TapticKeys`).

1. Quit TapticKeys (and turn off **Open at Login** if enabled), then drag **TapticKeys.app** from **Applications** to Trash — or remove it in Terminal:
   ```zsh
   osascript -e 'tell application "TapticKeys" to quit' 2>/dev/null || true
   pkill -x TapticKeysSettings 2>/dev/null || true
   rm -rf /Applications/TapticKeys.app
   defaults delete com.local.TapticKeys 2>/dev/null || true
   ```
2. *(Optional)* Remove **TapticKeys** from **System Settings → Privacy & Security → Accessibility** (and **General → Login Items & Extensions** if Open at Login was enabled).

## How It Works

1. `KeyEventMonitor` attaches a `.listenOnly` `CGEventTap` on the main run loop to observe `keyDown`, `keyUp`, `flagsChanged`, and media key events.
2. `TapticEngine` loads macOS’s `MultitouchSupport.framework` at runtime via `dlopen` and keeps an open `MTActuatorRef` to fire `MTActuatorActuate` with zero per-keystroke allocation.

> **Note:** Because `TapticKeys` uses private `MultitouchSupport.framework` APIs (`MTActuator*`) and is distributed without a paid Apple Developer ID, it is not available on the Mac App Store and is distributed directly as open-source software.
