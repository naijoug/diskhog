#!/bin/bash

# Submit a signed DiskHog DMG to Apple notary service, then staple and validate it.
#
# One-time credential setup:
#   xcrun notarytool store-credentials "DiskHogNotary" \
#     --apple-id "apple-id@example.com" \
#     --team-id "TEAMID" \
#     --password "app-specific-password"
#
# Usage:
#   ./scripts/notarize-and-staple.sh ./DiskHog-1.0.dmg

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

INPUT_DMG_PATH="${1:-$PROJECT_ROOT/DiskHog-1.0.dmg}"
if [[ "$INPUT_DMG_PATH" = /* ]]; then
    DMG_PATH="$INPUT_DMG_PATH"
else
    DMG_PATH="$(pwd)/$INPUT_DMG_PATH"
fi

cd "$PROJECT_ROOT"

NOTARY_PROFILE="${NOTARY_PROFILE:-DiskHogNotary}"
SUBMISSION_PLIST=""
NOTARY_LOG=""

cleanup() {
    if [ -n "$SUBMISSION_PLIST" ] && [ -f "$SUBMISSION_PLIST" ]; then
        rm "$SUBMISSION_PLIST"
    fi

    if [ -n "$NOTARY_LOG" ] && [ -f "$NOTARY_LOG" ]; then
        rm "$NOTARY_LOG"
    fi
}
trap cleanup EXIT

if [ ! -f "$DMG_PATH" ]; then
    echo "❌ Error: DMG not found at $DMG_PATH"
    exit 1
fi

if ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    echo "❌ Error: notarytool keychain profile '$NOTARY_PROFILE' is not available."
    echo "Create it with:"
    echo "xcrun notarytool store-credentials \"$NOTARY_PROFILE\" --apple-id <apple-id> --team-id <team-id> --password <app-specific-password>"
    exit 1
fi

echo "🔎 Verifying DMG signature before notarization..."
codesign --verify --verbose=2 "$DMG_PATH"

echo "📤 Submitting $DMG_PATH for notarization with profile '$NOTARY_PROFILE'..."
SUBMISSION_PLIST="$(mktemp)"
NOTARY_LOG="$(mktemp)"

submission_id_from_plist() {
    plutil -extract id raw "$SUBMISSION_PLIST" 2>/dev/null || true
}

status_from_plist() {
    plutil -extract status raw "$SUBMISSION_PLIST" 2>/dev/null || true
}

print_notary_log() {
    local submission_id=$1

    if [ -z "$submission_id" ]; then
        echo "⚠️  Notary submission did not return an id; no log can be fetched."
        return
    fi

    echo "📄 Fetching notarization log for submission $submission_id..."
    if xcrun notarytool log "$submission_id" "$NOTARY_LOG" \
        --keychain-profile "$NOTARY_PROFILE"; then
        cat "$NOTARY_LOG"
    else
        echo "⚠️  Could not fetch notarization log for submission $submission_id."
    fi
}

if ! xcrun notarytool submit "$DMG_PATH" \
    --keychain-profile "$NOTARY_PROFILE" \
    --wait \
    --output-format plist > "$SUBMISSION_PLIST"; then
    submission_id="$(submission_id_from_plist)"
    print_notary_log "$submission_id"
    echo "❌ Notarization submission failed."
    exit 1
fi

submission_id="$(submission_id_from_plist)"
submission_status="$(status_from_plist)"

echo "✅ Notary submission completed with status: ${submission_status:-<unknown>}"

if [ "$submission_status" != "Accepted" ]; then
    print_notary_log "$submission_id"
    echo "❌ Notarization did not complete with Accepted status."
    exit 1
fi

echo "📎 Stapling notarization ticket..."
xcrun stapler staple "$DMG_PATH"

echo "🔎 Validating stapled ticket..."
xcrun stapler validate "$DMG_PATH"

echo "🔎 Running Gatekeeper validation..."
spctl -a -vv -t open --context context:primary-signature "$DMG_PATH"

echo "✅ Notarization and stapling completed: $DMG_PATH"
