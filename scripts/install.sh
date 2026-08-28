#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
APP_NAME="Left"
BUNDLE_ID="local.firstmate.usagebar"
LEGACY_APP_NAME="UsageBar"
DESTINATION="${HOME:?HOME is required}/Applications/${APP_NAME}.app"
# Rollback copies must not live beside the install. LaunchServices scans
# ~/Applications and registers every bundle it finds, so a backup kept there
# becomes a second app claiming this identifier — and the captain's menu bar
# can end up showing the retired one. Application Support is not scanned.
ROLLBACK_ROOT="${HOME}/Library/Application Support/${APP_NAME}/Rollbacks"
LAUNCH=true
DRY_RUN=false
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"

usage() {
    echo "Usage: ./scripts/install.sh [--destination /absolute/${APP_NAME}.app] [--rollback-root /absolute/dir] [--no-launch] [--dry-run]"
}

# Withdraw a bundle's LaunchServices claim on the shared identifier. Safe on a
# path that no longer exists, so it works either side of a move.
unregister_bundle() {
    local bundle_path="$1"
    [[ -x "$LSREGISTER" ]] || return 0
    "$LSREGISTER" -u "$bundle_path" >/dev/null 2>&1 || true
}

# Retire one bundle into the rollback store: drop its registration, then move
# it out of any directory LaunchServices scans. The bundle is kept, never
# deleted, so a rollback is still a move back plus a reopen.
retire_bundle() {
    local bundle_path="$1"
    local retired="$2"
    unregister_bundle "$bundle_path"
    mkdir -p "$ROLLBACK_ROOT"
    mv -- "$bundle_path" "$retired"
    unregister_bundle "$retired"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --destination)
            [[ $# -ge 2 ]] || {
                echo "error: --destination needs a path" >&2
                exit 2
            }
            DESTINATION="$2"
            shift 2
            ;;
        --rollback-root)
            [[ $# -ge 2 ]] || {
                echo "error: --rollback-root needs a path" >&2
                exit 2
            }
            ROLLBACK_ROOT="$2"
            shift 2
            ;;
        --no-launch)
            LAUNCH=false
            shift
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

[[ "$(uname -s)" == "Darwin" ]] || {
    echo "error: ${APP_NAME} requires macOS" >&2
    exit 1
}
[[ "$DESTINATION" == /* && "$DESTINATION" == *.app ]] || {
    echo "error: destination must be an absolute .app path" >&2
    exit 2
}
[[ "$ROLLBACK_ROOT" == /* ]] || {
    echo "error: rollback root must be an absolute path" >&2
    exit 2
}
# The whole point of the rollback store is that it is somewhere LaunchServices
# does not scan, so it may never sit beside the install.
[[ "$ROLLBACK_ROOT" != "$(dirname -- "$DESTINATION")" ]] || {
    echo "error: rollback root must not be the install directory" >&2
    exit 2
}
command -v swift >/dev/null || {
    echo "error: install the Xcode command-line tools for Swift" >&2
    exit 1
}
command -v quota-axi >/dev/null || {
    echo "error: install quota-axi first: npm install -g quota-axi@0.1.13" >&2
    exit 1
}

# The pre-rename install lives beside the new one and shares its bundle
# identifier, so it has to be retired rather than left running.
LEGACY_APP="$(dirname -- "$DESTINATION")/${LEGACY_APP_NAME}.app"

if [[ "$DRY_RUN" == true ]]; then
    echo "would build ${APP_NAME} in release mode"
    echo "would render the app icon from the built binary"
    echo "would install a menu-only app at: $DESTINATION"
    echo "would keep rollback copies in: $ROLLBACK_ROOT"
    [[ -e "$LEGACY_APP" ]] && echo "would migrate and back up: $LEGACY_APP"
    [[ "$LAUNCH" == true ]] && echo "would launch: $DESTINATION"
    exit 0
fi

cd "$PROJECT_ROOT"
swift build -c release --product "$APP_NAME"
BIN_DIR="$(swift build -c release --show-bin-path)"
APP_BINARY="$BIN_DIR/$APP_NAME"
[[ -x "$APP_BINARY" ]] || {
    echo "error: release binary was not produced" >&2
    exit 1
}

mkdir -p "$PROJECT_ROOT/.build"
STAGING_ROOT="$(mktemp -d "$PROJECT_ROOT/.build/install.XXXXXX")"
[[ "$STAGING_ROOT" == "$PROJECT_ROOT"/.build/install.* ]] || {
    echo "error: unsafe staging path" >&2
    exit 1
}
cleanup() {
    rm -rf -- "$STAGING_ROOT"
}
trap cleanup EXIT

STAGED_APP="$STAGING_ROOT/${APP_NAME}.app"
CONTENTS="$STAGED_APP/Contents"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
ditto "$APP_BINARY" "$CONTENTS/MacOS/$APP_NAME"
chmod 755 "$CONTENTS/MacOS/$APP_NAME"

# The mark is drawn by the app itself, so the icon can never drift from the
# menu-bar template or from what the tests assert.
ICONSET="$STAGING_ROOT/${APP_NAME}.iconset"
"$APP_BINARY" --render-iconset "$ICONSET"
iconutil --convert icns --output "$CONTENTS/Resources/AppIcon.icns" "$ICONSET"
[[ -s "$CONTENTS/Resources/AppIcon.icns" ]] || {
    echo "error: app icon was not produced" >&2
    exit 1
}

INFO_PLIST="$CONTENTS/Info.plist"
plutil -create xml1 "$INFO_PLIST"
plutil -insert CFBundleDevelopmentRegion -string en "$INFO_PLIST"
plutil -insert CFBundleExecutable -string "$APP_NAME" "$INFO_PLIST"
plutil -insert CFBundleIconFile -string AppIcon "$INFO_PLIST"
# Deliberately unchanged by the rename: macOS keys login-item registration,
# TCC decisions, and keychain ACLs to this string.
plutil -insert CFBundleIdentifier -string "$BUNDLE_ID" "$INFO_PLIST"
plutil -insert CFBundleInfoDictionaryVersion -string 6.0 "$INFO_PLIST"
plutil -insert CFBundleName -string "$APP_NAME" "$INFO_PLIST"
plutil -insert CFBundleDisplayName -string "$APP_NAME" "$INFO_PLIST"
plutil -insert CFBundlePackageType -string APPL "$INFO_PLIST"
plutil -insert CFBundleShortVersionString -string 0.2.0 "$INFO_PLIST"
plutil -insert CFBundleVersion -string 2 "$INFO_PLIST"
plutil -insert LSMinimumSystemVersion -string 13.0 "$INFO_PLIST"
plutil -insert LSUIElement -bool true "$INFO_PLIST"
codesign --force --sign - "$STAGED_APP"
codesign --verify --strict "$STAGED_APP"

# Stop whatever is running from either bundle before replacing it, so the
# install never leaves two status items polling the same allowance.
quit_running_app() {
    local app_path="$1"
    [[ -e "$app_path" ]] || return 0
    if pgrep -f "$app_path/Contents/MacOS/" >/dev/null 2>&1; then
        pkill -f "$app_path/Contents/MacOS/" || true
        sleep 1
    fi
}
quit_running_app "$DESTINATION"
quit_running_app "$LEGACY_APP"

INSTALL_DIR="$(dirname -- "$DESTINATION")"
mkdir -p "$INSTALL_DIR"
STAMP="$(date +%Y%m%d%H%M%S)"
if [[ -e "$DESTINATION" ]]; then
    BACKUP="${ROLLBACK_ROOT}/${APP_NAME}.previous.${STAMP}.app"
    retire_bundle "$DESTINATION" "$BACKUP"
    echo "Previous app moved to: $BACKUP"
fi
# Migration: the pre-rename bundle is kept, not deleted, so the install can be
# rolled back by moving it straight back beside the install and reopening it.
if [[ -e "$LEGACY_APP" && "$LEGACY_APP" != "$DESTINATION" ]]; then
    LEGACY_BACKUP="${ROLLBACK_ROOT}/${LEGACY_APP_NAME}.previous.${STAMP}.app"
    retire_bundle "$LEGACY_APP" "$LEGACY_BACKUP"
    echo "Migrated from ${LEGACY_APP_NAME}; rollback copy: $LEGACY_BACKUP"
fi
# Earlier versions of this script left rollback copies beside the install,
# where LaunchServices registered them as rival claimants of the identifier.
# Sweep any that are still there, so one upgrade repairs an affected machine.
for stranded in "$INSTALL_DIR"/*.previous.*.app; do
    [[ -d "$stranded" ]] || continue
    retire_bundle "$stranded" "${ROLLBACK_ROOT}/$(basename -- "$stranded")"
    echo "Moved a stranded rollback copy out of the install directory:" \
        "$stranded"
done
ditto "$STAGED_APP" "$DESTINATION"

# Point LaunchServices at the bundle that just landed, so icon lookups and
# identifier-based launches resolve to it rather than to a retired copy.
if [[ -x "$LSREGISTER" ]]; then
    "$LSREGISTER" -f "$DESTINATION" >/dev/null 2>&1 || true
fi

echo "Installed ${APP_NAME} at: $DESTINATION"
echo "quota-axi version: $(quota-axi --version)"
if [[ "$LAUNCH" == true ]]; then
    # -a launches this exact bundle. Bare `open <path>` resolves through the
    # bundle identifier, which is shared with every retired copy.
    open -a "$DESTINATION"
    echo "Launched ${APP_NAME}. Look for the Claude and GPT marks with their" \
        "remaining percentages in the menu bar."
fi
