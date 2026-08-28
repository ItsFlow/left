#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/identity.sh"
cd "$PROJECT_ROOT"

bash -n scripts/identity.sh scripts/install.sh scripts/package-app.sh \
    scripts/package-dmg.sh scripts/verify.sh
shellcheck scripts/identity.sh scripts/install.sh scripts/package-app.sh \
    scripts/package-dmg.sh scripts/verify.sh
swift format lint --recursive Sources Tests Package.swift

# The provider marks are the vendors' own artwork, and the Swift that carries
# their geometry is generated from the vendored SVGs. Hand-editing it would
# redraw a trademark, so the generator has to agree with what is committed.
# `ProviderMarkProvenanceTests` covers the geometry itself; this catches drift
# in the manifest and the generated file's shape.
python3 scripts/vendor-provider-marks.py --check
swift test
swift build -c release --product Left

VERIFY_ROOT="$(mktemp -d "$PROJECT_ROOT/.build/verify.XXXXXX")"
[[ "$VERIFY_ROOT" == "$PROJECT_ROOT"/.build/verify.* ]] || {
    echo "error: unsafe verification path" >&2
    exit 1
}
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"
DMG_MOUNT=""

# Every bundle this script stages shares the installed app's identifier. Packaging
# one is enough for LaunchServices to register it, and deleting the directory does
# not withdraw the registration — that is how dozens of dead verify bundles came to
# claim the identifier and shadow the real install. Withdraw before deleting.
cleanup() {
    if [[ -n "$DMG_MOUNT" && -d "$DMG_MOUNT" ]]; then
        if [[ -x "$LSREGISTER" && -d "$DMG_MOUNT/${APP_NAME}.app" ]]; then
            "$LSREGISTER" -u "$DMG_MOUNT/${APP_NAME}.app" >/dev/null 2>&1 || true
        fi
        hdiutil detach "$DMG_MOUNT" -force >/dev/null 2>&1 || true
    fi
    if [[ -x "$LSREGISTER" ]]; then
        for bundle in "$VERIFY_ROOT"/*.app "$VERIFY_ROOT"/rollbacks/*.app; do
            [[ -d "$bundle" ]] || continue
            "$LSREGISTER" -u "$bundle" >/dev/null 2>&1 || true
        done
    fi
    rm -rf -- "$VERIFY_ROOT"
}
trap cleanup EXIT

# Claimants of the shared identifier that are registered under a given
# directory. Paths can contain spaces, so the path is taken whole.
claimants_under() {
    local root="$1"
    [[ -x "$LSREGISTER" ]] || return 0
    "$LSREGISTER" -dump 2>/dev/null | awk -v id="$BUNDLE_ID" -v root="$root" '
        /^path: / {
            p = $0
            sub(/^path: +/, "", p)
            sub(/ \(0x[0-9a-f]+\)$/, "", p)
        }
        /^identifier: / {
            i = $0
            sub(/^identifier: +/, "", i)
            if (i == id && p != "" && index(p, root) == 1) {
                print p
            }
        }
    '
}

# A stand-in for the pre-rename install, so the migration path is exercised
# rather than assumed.
LEGACY_APP="$VERIFY_ROOT/UsageBar.app"
mkdir -p "$LEGACY_APP/Contents/MacOS"
printf 'legacy\n' >"$LEGACY_APP/Contents/MacOS/UsageBar"

# A stand-in for a machine installed by an older script, which left rollback
# copies beside the app instead of in the rollback store.
STRANDED="$VERIFY_ROOT/Left.previous.20200101000000.app"
mkdir -p "$STRANDED/Contents/MacOS"
printf 'stranded\n' >"$STRANDED/Contents/MacOS/Left"

APP="$VERIFY_ROOT/Left.app"
ROLLBACKS="$VERIFY_ROOT/rollbacks"
./scripts/install.sh --destination "$APP" --rollback-root "$ROLLBACKS" \
    --no-launch

test -x "$APP/Contents/MacOS/Left"
plutil -extract LSUIElement raw "$APP/Contents/Info.plist" | grep -qx true
plutil -extract CFBundleName raw "$APP/Contents/Info.plist" | grep -qx Left
plutil -extract CFBundleDisplayName raw "$APP/Contents/Info.plist" \
    | grep -qx Left
plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist" \
    | grep -qx "$VERSION"
# The rename must not change the identifier: login-item registration, TCC
# decisions, and keychain ACLs are all keyed to it.
plutil -extract CFBundleIdentifier raw "$APP/Contents/Info.plist" \
    | grep -qx "$BUNDLE_ID"
codesign --verify --strict "$APP"

# The downloadable image is the same signed bundle plus an Applications
# symlink. Reuse the already-built app so verify does not compile twice.
DMG="$VERIFY_ROOT/${APP_NAME}.dmg"
./scripts/package-dmg.sh --app "$APP" --output "$DMG" --native
test -s "$DMG"
DMG_MOUNT="$VERIFY_ROOT/dmg-mount"
mkdir -p "$DMG_MOUNT"
hdiutil attach "$DMG" -readonly -nobrowse -mountpoint "$DMG_MOUNT" >/dev/null
test -x "$DMG_MOUNT/${APP_NAME}.app/Contents/MacOS/${APP_NAME}"
test -L "$DMG_MOUNT/Applications"
[[ "$(readlink "$DMG_MOUNT/Applications")" == /Applications ]]
codesign --verify --strict "$DMG_MOUNT/${APP_NAME}.app"
if [[ -x "$LSREGISTER" ]]; then
    "$LSREGISTER" -u "$DMG_MOUNT/${APP_NAME}.app" >/dev/null 2>&1 || true
fi
hdiutil detach "$DMG_MOUNT" >/dev/null
DMG_MOUNT=""

# The bundle has an icon, and the icon carries every size macOS asks for.
plutil -extract CFBundleIconFile raw "$APP/Contents/Info.plist" \
    | grep -qx AppIcon
test -s "$APP/Contents/Resources/AppIcon.icns"
iconutil --convert iconset --output "$VERIFY_ROOT/roundtrip.iconset" \
    "$APP/Contents/Resources/AppIcon.icns"
for size in 16 32 128 256 512; do
    test -f "$VERIFY_ROOT/roundtrip.iconset/icon_${size}x${size}.png"
    test -f "$VERIFY_ROOT/roundtrip.iconset/icon_${size}x${size}@2x.png"
done

# Migration kept the previous bundle as rollback evidence instead of deleting
# it, and left no second copy of the old name in place.
test ! -e "$LEGACY_APP"
ROLLBACK_COUNT=0
for candidate in "$ROLLBACKS"/UsageBar.previous.*.app; do
    [[ -d "$candidate" ]] || continue
    test -f "$candidate/Contents/MacOS/UsageBar"
    ROLLBACK_COUNT=$((ROLLBACK_COUNT + 1))
done
[[ "$ROLLBACK_COUNT" -eq 1 ]] || {
    echo "error: expected exactly one rollback copy of the previous app" >&2
    exit 1
}

# The rollback copy left beside the app by an older install is swept into the
# rollback store, and its contents survive the move.
test ! -e "$STRANDED"
test -f "$ROLLBACKS/Left.previous.20200101000000.app/Contents/MacOS/Left"

# The regression that put the retired app in the captain's menu bar: exactly one
# bundle in the install directory may claim the identifier. A rollback copy kept
# beside the app is a second claimant, and LaunchServices is free to prefer it.
INSTALL_DIR="$(dirname -- "$APP")"
CLAIMANTS=0
for candidate in "$INSTALL_DIR"/*.app; do
    [[ -d "$candidate" ]] || continue
    plutil -extract CFBundleIdentifier raw "$candidate/Contents/Info.plist" \
        2>/dev/null | grep -qx "$BUNDLE_ID" || continue
    CLAIMANTS=$((CLAIMANTS + 1))
    [[ "$candidate" == "$APP" ]] || {
        echo "error: $candidate also claims $BUNDLE_ID beside the install" >&2
        exit 1
    }
done
[[ "$CLAIMANTS" -eq 1 ]] || {
    echo "error: expected exactly one bundle claiming $BUNDLE_ID, got" \
        "$CLAIMANTS" >&2
    exit 1
}

# And no retired bundle may keep a LaunchServices claim: the rollback store is
# outside the scanned directories, and install.sh unregisters as it retires.
while IFS= read -r registered; do
    [[ -n "$registered" ]] || continue
    [[ "$registered" == "$APP" ]] && continue
    echo "error: $registered is still registered as $BUNDLE_ID" >&2
    exit 1
done < <(claimants_under "$VERIFY_ROOT")

# Installing is not allowed to register a login item or a launch agent; the
# app's start-up behaviour stays exactly as the user set it.
test ! -e "$HOME/Library/LaunchAgents/local.firstmate.usagebar.plist"
if grep -rqE 'SMAppService|LaunchAgents|LSSharedFileList' \
    Sources scripts/install.sh; then
    echo "error: unexpected login-item machinery" >&2
    exit 1
fi

# The provider contract is fixed: no --full, no credentials, no interval drift.
grep -q 'arguments = \["--provider", "claude,codex,grok", "--json"\]' \
    Sources/LeftCore/QuotaAXIAdapter.swift
grep -q 'withTimeInterval: 300' Sources/Left/AppDelegate.swift
if grep -rq -- '--full' Sources; then
    echo "error: quota-axi --full must never be invoked" >&2
    exit 1
fi

"$APP/Contents/MacOS/Left" \
    --render-preview \
    "$PROJECT_ROOT/Fixtures/demo-quota.json" \
    "$VERIFY_ROOT/demo.png"
sips -g pixelWidth -g pixelHeight "$VERIFY_ROOT/demo.png" \
    | grep -q "pixelWidth: 340"
# The surface hugs its content: this is PopoverLayout.surfaceHeight for the
# fixture, held by PopoverLayoutTests, not a fixed frame with a void in it.
sips -g pixelWidth -g pixelHeight "$VERIFY_ROOT/demo.png" \
    | grep -q "pixelHeight: 430"
# The committed evidence has to match what the current build renders.
cmp -s "$VERIFY_ROOT/demo.png" "$PROJECT_ROOT/docs/demo.png" || {
    echo "error: docs/demo.png is stale; re-render it" >&2
    exit 1
}

# The menu-bar readout is committed evidence too, so a change in glyphs, digit
# metrics, or width cannot land unseen.
"$APP/Contents/MacOS/Left" \
    --render-status \
    "$PROJECT_ROOT/Fixtures/demo-quota.json" \
    "$VERIFY_ROOT/menubar.png"
sips -g pixelWidth -g pixelHeight "$VERIFY_ROOT/menubar.png" \
    | grep -q "pixelHeight: 32"
STATUS_WIDTH="$(sips -g pixelWidth "$VERIFY_ROOT/menubar.png" \
    | awk '/pixelWidth/ {print $2}')"
# Rendered at 2x, so this is a 90-180 pt status item: three marks, still
# never wide enough to push the rest of the menu bar off a laptop display.
[[ "$STATUS_WIDTH" -gt 180 && "$STATUS_WIDTH" -lt 360 ]] || {
    echo "error: the status item is $STATUS_WIDTH px at 2x" >&2
    exit 1
}
cmp -s "$VERIFY_ROOT/menubar.png" "$PROJECT_ROOT/docs/menubar.png" || {
    echo "error: docs/menubar.png is stale; re-render it" >&2
    exit 1
}

if rg -n \
    '(sk-ant-[A-Za-z0-9_-]{12,}|sk-proj-[A-Za-z0-9_-]{12,}|Bearer [A-Za-z0-9._-]{20,})' \
    --glob '!.build/**' \
    .; then
    echo "error: possible credential material found" >&2
    exit 1
fi

git diff --check
echo "Left verification passed"
