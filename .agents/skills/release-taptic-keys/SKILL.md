---
name: release-taptic-keys
description: Maintainer workflow for versioning, building the universal macOS DMG, and publishing a GitHub Release for TapticKeys using scripts/release.sh. Use when the user asks to cut, tag, dry-run, or publish a new TapticKeys release.
---

# Releasing TapticKeys

This skill documents the maintainer-only release workflow for `taptic-keys`. Do **not** add release publishing commands to public docs (`README.md` or `CONTRIBUTING.md`).

## Prerequisites

- Clean git working tree on `main` (unless explicitly passing `--allow-dirty`)
- Authenticated GitHub CLI (`gh auth status`)
- Swift toolchain / Xcode Command Line Tools installed

## Release Script (`scripts/release.sh`)

```zsh
./scripts/release.sh <version> [options]
```

### Options

| Flag | Description |
| --- | --- |
| `<version>` | Semver version, with or without leading `v` (e.g. `0.2.1` or `v0.2.1`) |
| `-t, --title <text>` | Release title (default: `TapticKeys v<version>`) |
| `-n, --notes <text>` | Custom release notes (automatically appended with install & SHA-256 details) |
| `-f, --notes-file <path>` | Read custom release notes from a file |
| `--draft` | Create the GitHub release as a draft |
| `--prerelease` | Mark as a pre-release |
| `--skip-build` | Reuse existing `build/TapticKeys.dmg` instead of rebuilding |
| `--allow-dirty` | Allow running with uncommitted changes |
| `--dry-run` | Preview every step without modifying plists, tagging, or publishing |

## Standard Release Procedure

1. **Confirm version & changelog notes** with the user (check `git log $(git describe --tags --abbrev=0)..HEAD --oneline` to summarize changes since the previous tag).
2. **Dry-run first** if anything is uncertain:
   ```zsh
   ./scripts/release.sh <version> --dry-run
   ```
3. **Publish the release:**
   ```zsh
   ./scripts/release.sh <version> --notes "<changelog summary>"
   ```
   `scripts/release.sh` updates `Resources/Info.plist` and `Resources/SettingsInfo.plist`, builds the universal (`arm64` + `x86_64`) `build/TapticKeys.dmg`, commits/tags `v<version>`, pushes to `origin`, and publishes the GitHub Release with `TapticKeys.dmg` and its SHA-256 checksum.
4. **Update landing page version (if `taptic-keys-web` is in the workspace):**
   - Update `APP_VERSION` in `taptic-keys-web/app/page.tsx` to `v<version>`, verify `npm run build`, and commit/push when requested.
5. **Verify the live release:**
   ```zsh
   gh release view v<version>
   ```
