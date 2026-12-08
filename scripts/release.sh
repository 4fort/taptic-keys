#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

INFO_PLIST="$ROOT_DIR/Resources/Info.plist"
SETTINGS_PLIST="$ROOT_DIR/Resources/SettingsInfo.plist"
DMG_PATH="$ROOT_DIR/build/TapticKeys.dmg"

usage() {
    cat <<'EOF'
Usage: ./scripts/release.sh <version> [options]

Automates building the universal TapticKeys.dmg installer and publishing a GitHub Release.

Arguments:
  <version>                Semver version, with or without leading "v" (e.g. 0.1.0 or v0.1.0)

Options:
  -t, --title <text>       Release title (default: "TapticKeys v<version>")
  -n, --notes <text>       Custom release notes (appended with install & SHA-256 details)
  -f, --notes-file <path>  Read custom release notes from a file
      --draft              Create release as a GitHub draft
      --prerelease         Mark release as a pre-release
      --skip-build         Reuse existing build/TapticKeys.dmg instead of rebuilding
      --allow-dirty        Allow running with uncommitted changes in the working tree
      --dry-run            Preview steps without modifying files, tagging, or publishing
  -h, --help               Show this help message

Examples:
  ./scripts/release.sh 0.1.0
  ./scripts/release.sh v0.2.0 --notes "Improved trackpad sleep recovery."
  ./scripts/release.sh 0.2.0-beta.1 --prerelease --draft
  ./scripts/release.sh 0.1.0 --dry-run
EOF
}

RAW_VERSION=""
TITLE=""
NOTES=""
NOTES_FILE=""
IS_DRAFT=0
IS_PRERELEASE=0
SKIP_BUILD=0
ALLOW_DIRTY=0
DRY_RUN=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        -t|--title)
            [ "$#" -ge 2 ] || { echo "Error: $1 requires a value" >&2; exit 1; }
            TITLE="$2"
            shift 2
            ;;
        -n|--notes)
            [ "$#" -ge 2 ] || { echo "Error: $1 requires a value" >&2; exit 1; }
            NOTES="$2"
            shift 2
            ;;
        -f|--notes-file)
            [ "$#" -ge 2 ] || { echo "Error: $1 requires a value" >&2; exit 1; }
            NOTES_FILE="$2"
            shift 2
            ;;
        --draft)
            IS_DRAFT=1
            shift
            ;;
        --prerelease)
            IS_PRERELEASE=1
            shift
            ;;
        --skip-build)
            SKIP_BUILD=1
            shift
            ;;
        --allow-dirty)
            ALLOW_DIRTY=1
            shift
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "Error: Unknown option '$1'" >&2
            usage >&2
            exit 1
            ;;
        *)
            if [ -z "$RAW_VERSION" ]; then
                RAW_VERSION="$1"
                shift
            else
                echo "Error: Unexpected argument '$1'" >&2
                usage >&2
                exit 1
            fi
            ;;
    esac
done

if [ -z "$RAW_VERSION" ]; then
    echo "Error: Missing <version> argument." >&2
    echo "" >&2
    usage >&2
    exit 1
fi

if [ -n "$NOTES" ] && [ -n "$NOTES_FILE" ]; then
    echo "Error: Use either --notes or --notes-file, not both." >&2
    exit 1
fi

if [ -n "$NOTES_FILE" ] && [ ! -f "$NOTES_FILE" ]; then
    echo "Error: Notes file not found: $NOTES_FILE" >&2
    exit 1
fi

# Normalize version ("v0.1.0" -> VERSION="0.1.0", TAG="v0.1.0")
VERSION="${RAW_VERSION#v}"
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-.][0-9A-Za-z.]+)?$ ]]; then
    echo "Error: Invalid version '$RAW_VERSION' (expected semver like 0.1.0 or v0.1.0)" >&2
    exit 1
fi

TAG="v${VERSION}"
if [ -z "$TITLE" ]; then
    TITLE="TapticKeys ${TAG}"
fi

# Preflight checks
if ! command -v gh >/dev/null 2>&1; then
    echo "Error: GitHub CLI (gh) is required. Install with: brew install gh" >&2
    exit 1
fi

if [ "$DRY_RUN" -eq 0 ]; then
    if ! gh auth status >/dev/null 2>&1; then
        echo "Error: GitHub CLI is not authenticated. Run: gh auth login" >&2
        exit 1
    fi

    if [ "$ALLOW_DIRTY" -eq 0 ] && [ -n "$(git status --porcelain)" ]; then
        echo "Error: Working tree has uncommitted changes. Commit/stash first or pass --allow-dirty." >&2
        exit 1
    fi

    if git rev-parse -q --verify "refs/tags/${TAG}" >/dev/null 2>&1; then
        echo "Error: Local git tag '${TAG}' already exists." >&2
        exit 1
    fi

    if gh release view "$TAG" >/dev/null 2>&1; then
        echo "Error: GitHub release '${TAG}' already exists." >&2
        exit 1
    fi
fi

CURRENT_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$INFO_PLIST")"
CURRENT_BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$INFO_PLIST")"
NEXT_BUILD="$((CURRENT_BUILD + 1))"

echo "Release plan:"
echo "  Version : ${VERSION} (current plist: ${CURRENT_VERSION}, build ${CURRENT_BUILD})"
echo "  Tag     : ${TAG}"
echo "  Title   : ${TITLE}"
echo "  Flags   : draft=${IS_DRAFT}, prerelease=${IS_PRERELEASE}, skip-build=${SKIP_BUILD}, dry-run=${DRY_RUN}"
echo ""

# 1. Sync version in both plists if changed
if [ "$CURRENT_VERSION" != "$VERSION" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] Would bump CFBundleShortVersionString -> ${VERSION} and CFBundleVersion -> ${NEXT_BUILD} in Info.plist & SettingsInfo.plist"
        echo "[dry-run] Would commit version bump and push current branch"
    else
        /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$INFO_PLIST"
        /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${NEXT_BUILD}" "$INFO_PLIST"
        /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$SETTINGS_PLIST"
        /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${NEXT_BUILD}" "$SETTINGS_PLIST"

        git add "$INFO_PLIST" "$SETTINGS_PLIST"
        git commit -m "chore(release): bump version to ${TAG}"
        git push
    fi
fi

# 2. Build universal drag-and-drop DMG
if [ "$SKIP_BUILD" -eq 1 ]; then
    if [ ! -f "$DMG_PATH" ]; then
        echo "Error: --skip-build was set, but $DMG_PATH does not exist." >&2
        exit 1
    fi
    echo "Reusing existing $DMG_PATH"
else
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] Would run: ./scripts/build_dmg.sh"
    else
        "$ROOT_DIR/scripts/build_dmg.sh"
    fi
fi

DMG_SHA256="<computed-after-build>"
if [ -f "$DMG_PATH" ]; then
    DMG_SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
fi

# 3. Compose release notes
NOTES_TMP="$(mktemp -t taptickeys-release-notes.XXXXXX.md)"
trap 'rm -f "$NOTES_TMP"' EXIT

{
    if [ -n "$NOTES_FILE" ]; then
        cat "$NOTES_FILE"
        echo ""
    elif [ -n "$NOTES" ]; then
        printf "%s\n\n" "$NOTES"
    fi

    cat <<EOF
### Install
1. Download **\`TapticKeys.dmg\`** below and drag **TapticKeys.app** into **Applications**.
2. **Unsigned open-source app:** On first launch, allow via **System Settings → Privacy & Security → Open Anyway**, or run:
   \`\`\`zsh
   xattr -cr /Applications/TapticKeys.app
   \`\`\`
3. Grant **Accessibility** permission in **System Settings → Privacy & Security → Accessibility**.

### Verification
- **Architecture:** Universal (\`arm64\` + \`x86_64\`), macOS 13.0+
- **SHA-256 (\`TapticKeys.dmg\`):** \`${DMG_SHA256}\`
EOF
} > "$NOTES_TMP"

# 4. Publish GitHub Release
GH_ARGS=(
    release create "$TAG" "$DMG_PATH"
    --title "$TITLE"
)

if [ -z "$NOTES" ] && [ -z "$NOTES_FILE" ]; then
    GH_ARGS+=(--notes "$(cat "$NOTES_TMP")" --generate-notes)
else
    GH_ARGS+=(--notes-file "$NOTES_TMP")
fi

if [ "$IS_DRAFT" -eq 1 ]; then
    GH_ARGS+=(--draft)
fi

if [ "$IS_PRERELEASE" -eq 1 ]; then
    GH_ARGS+=(--prerelease)
fi

if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] Would run: gh ${GH_ARGS[*]}"
    echo ""
    echo "[dry-run] Generated release notes:"
    echo "----------------------------------------"
    cat "$NOTES_TMP"
    echo "----------------------------------------"
    exit 0
fi

RELEASE_URL="$(gh "${GH_ARGS[@]}")"
echo ""
echo "Published release: ${RELEASE_URL}"
if [ "$IS_DRAFT" -eq 0 ] && [ "$IS_PRERELEASE" -eq 0 ]; then
    REPO_NWO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
    echo "Direct latest DMG: https://github.com/${REPO_NWO}/releases/latest/download/TapticKeys.dmg"
fi
