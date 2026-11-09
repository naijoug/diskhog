#!/bin/bash
# Xcode's Code Sign on Copy does not re-sign Sparkle's nested executables.
# Follow Sparkle's inside-out signing order; never use --deep when signing.
set -euo pipefail
APP="${1:?Usage: sign-sparkle.sh DiskHog.app}"
IDENTITY="${DEVELOPER_ID_APPLICATION:?Developer ID identity required}"
TEAM="${DEVELOPMENT_TEAM:?Apple team required}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework"
CONTENTS="$FRAMEWORK/Versions/B"
TARGETS=("$CONTENTS/XPCServices/Installer.xpc" "$CONTENTS/XPCServices/Downloader.xpc" "$CONTENTS/Autoupdate" "$CONTENTS/Updater.app" "$FRAMEWORK")
for target in "${TARGETS[@]}"; do
    [ -e "$target" ] || { echo "Missing Sparkle signing target: $target"; exit 1; }
    if [[ "$target" = */Downloader.xpc ]]; then
        codesign --force --sign "$IDENTITY" --options runtime --timestamp --preserve-metadata=entitlements "$target"
    else
        codesign --force --sign "$IDENTITY" --options runtime --timestamp "$target"
    fi
done
codesign --force --sign "$IDENTITY" --options runtime --timestamp \
    --entitlements "$SCRIPT_DIR/../DiskHog/DiskHog.entitlements" "$APP"
for target in "${TARGETS[@]}" "$APP"; do
    metadata="$(codesign -dv --verbose=4 "$target" 2>&1)"
    actual_team="$(sed -n 's/^TeamIdentifier=//p' <<< "$metadata")"
    [ "$actual_team" = "$TEAM" ] || { echo "Signing team mismatch: $target"; exit 1; }
    grep -q '^Timestamp=' <<< "$metadata" || { echo "Missing secure timestamp: $target"; exit 1; }
    codesign --verify --strict "$target"
done
codesign --verify --deep --strict "$APP"
