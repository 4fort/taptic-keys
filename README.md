# TapticKeys

A lightweight macOS menu-bar utility written in pure **Swift + AppKit** that triggers your MacBook’s Force Touch trackpad Taptic Engine on keystrokes for a tactile, mechanical-style click feel and sound.

## Features

- **Minimal footprint:** Pure AppKit (`NSStatusBar` / `NSMenu`, no SwiftUI or WebView); the Settings window is allocated lazily only when opened.
- **Low-latency keystroke listener:** Uses a passive `.listenOnly` `CGEventTap` so typing is never blocked or delayed, and filters out key-repeat events.
- **Feel Profiles:** `Whisper`, `Pebble`, `Velvet`, `Spark`, `Obsidian`, `Anvil`, and `Custom`, paired with 4 global **Strength** levels (`Soft`, `Medium`, `Firm`, `Max`).
- **Native Config UI (`Settings…` / `⌘,`):**
  - Per-event actuation ID pickers (`1, 2, 3, 4, 5, 6, 15, 16`) with **Test** buttons
  - Optional heavier pulse for `Space`, `Return`, `Tab`, `Delete`, and `Escape`
  - Optional **Trigger on Key Up**
  - **Launch at Login** (`SMAppService.mainApp`)

## Requirements

- macOS 13.0 or later
- A Mac with a Force Touch trackpad (e.g. MacBook Pro/Air or external Magic Trackpad)
- Swift toolchain / Xcode Command Line Tools (to build from source)

## Build & Run

```zsh
./scripts/build_app.sh
open build/TapticKeys.app
```

On first launch, grant **Accessibility** permission in **System Settings → Privacy & Security → Accessibility** so `TapticKeys` can observe global keystrokes.

## How It Works

1. `KeyEventMonitor` attaches a `.listenOnly` `CGEventTap` on the main run loop to observe `keyDown` and `keyUp` events.
2. `TapticEngine` loads macOS’s `MultitouchSupport.framework` at runtime via `dlopen` and keeps an open `MTActuatorRef` to fire `MTActuatorActuate` with zero per-keystroke allocation.

> **Note:** Because `TapticKeys` uses private `MultitouchSupport.framework` APIs (`MTActuator*`), it is intended for personal/open-source use and is not eligible for Mac App Store distribution.
