# Contributing to TapticKeys

Thanks for your interest in contributing to **TapticKeys**! This guide covers building from source, packaging local `.dmg` installers, and the app's internal architecture.

## Prerequisites

- macOS 13.0 (Ventura) or later
- Swift toolchain / Xcode Command Line Tools (`xcode-select --install`)
- A Mac with a Force Touch trackpad (or external Magic Trackpad) to test haptic actuation

## Build from Source

```zsh
# Clone the repository
git clone https://github.com/4fort/taptic-keys.git
cd taptic-keys

# Build for your current Mac architecture and launch
./scripts/build_app.sh
open build/TapticKeys.app

# Build a universal binary (Apple Silicon + Intel)
./scripts/build_app.sh --universal
```

## Packaging Locally

```zsh
# Package a drag-and-drop universal DMG installer
./scripts/build_dmg.sh
```

### Scripts Overview

- `scripts/build_app.sh` — Compiles the `TapticKeys` AppKit daemon and on-demand `TapticKeysSettings` SwiftUI helper into `build/TapticKeys.app` (supports `--universal`).
- `scripts/build_dmg.sh` — Packages a drag-and-drop universal `TapticKeys.dmg` with custom Finder layout and background.
- `scripts/generate_dmg_background.swift` — Generates the dark Machined Titanium `.dmg` installer background artwork.
- `scripts/install.sh` — End-user Terminal installer that downloads the latest release `.dmg`, installs to `/Applications`, clears quarantine, and relaunches.

## How It Works

1. **`KeyEventMonitor`** attaches a passive `.listenOnly` `CGEventTap` on the main run loop to observe `keyDown`, `keyUp`, `flagsChanged`, and media key events without blocking or delaying input, filtering out key-repeat events.
2. **`TapticEngine`** loads macOS’s private `MultitouchSupport.framework` at runtime via `dlopen` and keeps an open `MTActuatorRef` to fire `MTActuatorActuate` with zero per-keystroke allocation and automatic recovery after wake/sleep.
3. **`TapticKeysSettings`** runs lazily as a separate SwiftUI helper binary only when the user opens **Settings… (`⌘,`)**, keeping the always-on `NSStatusBar` daemon lightweight.

## Pull Requests

- Keep changes focused and verify `./scripts/build_app.sh` succeeds cleanly before opening a PR.
- Respect TapticKeys' core constraints: pure Swift + AppKit/SwiftUI, zero network calls, zero telemetry, and zero typing latency.
