#!/usr/bin/env bash
set -Eeuo pipefail

# Build (prefer universal), ad-hoc or Developer ID sign, verify, and write
# .build/Left.dmg. Never installs or replaces ~/Applications/Left.app.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/identity.sh"

OUTPUT="$PROJECT_ROOT/.build/${APP_NAME}.dmg"
EXISTING_APP=""
UNIVERSAL=true
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"

usage() {
    echo "Usage: ./scripts/package-dmg.sh [--output /absolute/${APP_NAME}.dmg] [--app /absolute/${APP_NAME}.app] [--native]"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --output)
            [[ $# -ge 2 ]] || {
                echo "error: --output needs a path" >&2
                exit 2
            }
            OUTPUT="$2"
            shift 2
            ;;
        --app)
            [[ $# -ge 2 ]] || {
                echo "error: --app needs a path" >&2
                exit 2
            }
            EXISTING_APP="$2"
            shift 2
            ;;
        --native)
            UNIVERSAL=false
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
[[ "$OUTPUT" == /* && "$OUTPUT" == *.dmg ]] || {
    echo "error: output must be an absolute .dmg path" >&2
    exit 2
}
LIVE_INSTALL="${HOME:?HOME is required}/Applications/${APP_NAME}.app"
[[ "$OUTPUT" != "$LIVE_INSTALL" ]] || {
    echo "error: refusing to write the live install path" >&2
    exit 2
}

if [[ -n "$EXISTING_APP" ]]; then
    [[ "$EXISTING_APP" == /* && -d "$EXISTING_APP" ]] || {
        echo "error: --app must be an existing absolute .app directory" >&2
        exit 2
    }
    [[ "$EXISTING_APP" != "$LIVE_INSTALL" ]] || {
        echo "error: refusing to read the live install path; pass a staged bundle" >&2
        exit 2
    }
fi

mkdir -p "$(dirname -- "$OUTPUT")" "$PROJECT_ROOT/.build"
WORK="$(mktemp -d "$PROJECT_ROOT/.build/dmg.XXXXXX")"
[[ "$WORK" == "$PROJECT_ROOT"/.build/dmg.* ]] || {
    echo "error: unsafe staging path" >&2
    exit 1
}

MOUNT=""
unregister_bundle() {
    local bundle_path="$1"
    [[ -x "$LSREGISTER" ]] || return 0
    [[ -d "$bundle_path" ]] || return 0
    "$LSREGISTER" -u "$bundle_path" >/dev/null 2>&1 || true
}

cleanup() {
    if [[ -n "$MOUNT" ]]; then
        unregister_bundle "$MOUNT/${APP_NAME}.app"
        if [[ -d "$MOUNT" ]]; then
            hdiutil detach "$MOUNT" -force >/dev/null 2>&1 || true
        fi
    fi
    rm -rf -- "$WORK"
}
trap cleanup EXIT

PAYLOAD="$WORK/payload"
mkdir -p "$PAYLOAD"
STAGED_APP="$PAYLOAD/${APP_NAME}.app"

if [[ -n "$EXISTING_APP" ]]; then
    ditto "$EXISTING_APP" "$STAGED_APP"
else
    PACKAGE_ARGS=(--destination "$STAGED_APP")
    if [[ "$UNIVERSAL" == true ]]; then
        PACKAGE_ARGS+=(--universal)
    fi
    "$SCRIPT_DIR/package-app.sh" "${PACKAGE_ARGS[@]}"
fi

[[ -x "$STAGED_APP/Contents/MacOS/$APP_NAME" ]] || {
    echo "error: staged app is missing its executable" >&2
    exit 1
}
if [[ "$UNIVERSAL" == true ]]; then
    ARCHS="$(lipo -archs "$STAGED_APP/Contents/MacOS/$APP_NAME" 2>/dev/null || true)"
    [[ " $ARCHS " == *" arm64 "* && " $ARCHS " == *" x86_64 "* ]] || {
        echo "error: staged app must contain arm64 + x86_64; pass --native for native-only output" >&2
        exit 1
    }
fi
codesign --verify --strict "$STAGED_APP"

ln -s /Applications "$PAYLOAD/Applications"

SCRATCH="$WORK/${APP_NAME}.scratch.dmg"
rm -f -- "$SCRATCH"
hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$PAYLOAD" \
    -ov \
    -format UDZO \
    "$SCRATCH" >/dev/null

MOUNT="$WORK/mnt"
mkdir -p "$MOUNT"
hdiutil attach "$SCRATCH" -readonly -nobrowse -mountpoint "$MOUNT" >/dev/null
[[ -d "$MOUNT/${APP_NAME}.app" ]] || {
    echo "error: disk image is missing ${APP_NAME}.app" >&2
    exit 1
}
[[ -L "$MOUNT/Applications" && "$(readlink "$MOUNT/Applications")" == /Applications ]] || {
    echo "error: disk image is missing the Applications symlink" >&2
    exit 1
}
codesign --verify --strict "$MOUNT/${APP_NAME}.app"
unregister_bundle "$MOUNT/${APP_NAME}.app"
hdiutil detach "$MOUNT" >/dev/null
MOUNT=""

mv -f -- "$SCRATCH" "$OUTPUT"

echo "Wrote $OUTPUT"
codesign -dv --verbose=2 "$STAGED_APP" 2>&1 | grep -E '^(Authority|Signature|Identifier|Format)=' || true
echo "Architectures: $(lipo -archs "$STAGED_APP/Contents/MacOS/$APP_NAME")"
