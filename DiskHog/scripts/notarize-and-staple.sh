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
xcrun notarytool submit "$DMG_PATH" \
    --keychain-profile "$NOTARY_PROFILE" \
    --wait

echo "📎 Stapling notarization ticket..."
xcrun stapler staple "$DMG_PATH"

echo "🔎 Validating stapled ticket..."
xcrun stapler validate "$DMG_PATH"

echo "🔎 Running Gatekeeper validation..."
spctl -a -vv -t open --context context:primary-signature "$DMG_PATH"

echo "✅ Notarization and stapling completed: $DMG_PATH"
