#!/bin/bash

# DiskHog Complete Build and Package Script
# This script performs the complete build and packaging process.
#
# Usage:
#   ./scripts/build-and-package.sh
#   DEVELOPER_ID_APPLICATION="Developer ID Application: Name (TEAMID)" ./scripts/build-and-package.sh --notarize

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

APP_NAME="DiskHog"
DMG_PATH=""
CREATE_UPDATES=0
RUN_NOTARIZATION=0
NON_INTERACTIVE=0
NOTARY_PROFILE="${NOTARY_PROFILE:-DiskHogNotary}"

for arg in "$@"; do
    case "$arg" in
        --updates)
            CREATE_UPDATES=1
            ;;
        --notarize)
            RUN_NOTARIZATION=1
            ;;
        --yes|-y)
            NON_INTERACTIVE=1
            ;;
        --help|-h)
            echo "Usage: ./scripts/build-and-package.sh [--notarize] [--updates] [--yes]"
            echo ""
            echo "Environment:"
            echo "  DEVELOPER_ID_APPLICATION  Developer ID Application signing identity"
            echo "  DEVELOPMENT_TEAM          Apple Developer team ID for distribution"
            echo "  NOTARY_PROFILE            notarytool keychain profile (default: DiskHogNotary)"
            echo "  SKIP_DMG_SIGN=1           allow local unsigned DMG packaging"
            echo "  SKIP_SMOKE_LAUNCH=1       skip app startup smoke test"
            exit 0
            ;;
        *)
            echo "❌ Unknown argument: $arg"
            echo "Run ./scripts/build-and-package.sh --help for usage."
            exit 1
            ;;
    esac
done

if [ "$CREATE_UPDATES" = "1" ] && [ "$RUN_NOTARIZATION" != "1" ]; then
    echo '--updates requires --notarize; unsigned updates are never generated.'
    exit 1
fi
if [ "$RUN_NOTARIZATION" = "1" ]; then
    if [ "${SKIP_DMG_SIGN:-0}" = 1 ] || [ "${SKIP_SMOKE_LAUNCH:-0}" = 1 ]; then
        echo 'Distribution cannot skip DMG signing or startup verification.'
        exit 1
    fi
    if [ -z "${DEVELOPER_ID_APPLICATION:-}" ]; then
        echo "❌ --notarize requires DEVELOPER_ID_APPLICATION to be set."
        exit 1
    fi

    if ! security find-identity -v -p codesigning | grep -Fq "$DEVELOPER_ID_APPLICATION"; then
        echo "❌ Developer ID signing identity is not available: $DEVELOPER_ID_APPLICATION"
        echo "Run: security find-identity -v -p codesigning"
        exit 1
    fi

    if ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
        echo "❌ notarytool keychain profile '$NOTARY_PROFILE' is not available."
        echo "Create it with:"
        echo "xcrun notarytool store-credentials \"$NOTARY_PROFILE\" --apple-id <apple-id> --team-id <team-id> --password <app-specific-password>"
        exit 1
    fi
fi

echo "🚀 DiskHog Complete Build and Package Process"
echo "=============================================="
echo ""

if [ "$CREATE_UPDATES" = "1" ]; then
    "$SCRIPT_DIR/prepare-updates.sh" --preflight
fi

# Step 1: Verify configuration
echo "Step 1: Verifying build configuration..."
"$SCRIPT_DIR/verify-build-config.sh"
echo ""

# Ask user to continue unless explicitly running non-interactively.
if [ "$NON_INTERACTIVE" != "1" ]; then
    read -r -p "Continue with build? (y/n) " REPLY
    echo ""
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Build cancelled."
        exit 0
    fi
fi

# Step 2: Build release
echo ""
echo "Step 2: Building release..."
"$SCRIPT_DIR/build-release.sh"
APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' ./build/Build/Products/Release/DiskHog.app/Contents/Info.plist)"
DMG_PATH="./${APP_NAME}-${APP_VERSION}.dmg"
echo ""

# Step 3: Smoke-test built app launch
if [ "${SKIP_SMOKE_LAUNCH:-0}" = "1" ]; then
    echo "Step 3: Skipping app startup smoke test..."
else
    echo "Step 3: Running app startup smoke test..."
    "$SCRIPT_DIR/smoke-launch.sh"
fi
echo ""

# Staple the app itself so the update ZIP contains an offline-verifiable app.
if [ "$RUN_NOTARIZATION" = "1" ]; then
    NOTARY_EVIDENCE_DIR="$PROJECT_ROOT/build/notary-evidence" \
        "$SCRIPT_DIR/notarize-and-staple.sh" "$PROJECT_ROOT/build/Build/Products/Release/DiskHog.app"
fi

# Step 4: Create DMG
echo ""
echo "Step 4: Creating DMG installer..."
if [ "$RUN_NOTARIZATION" = "1" ]; then
    REQUIRE_DMG_SIGN=1 "$SCRIPT_DIR/create-dmg.sh"
else
    "$SCRIPT_DIR/create-dmg.sh"
fi
echo ""

# Step 5: Notarize and staple, when requested
if [ "$RUN_NOTARIZATION" = "1" ]; then
    echo ""
    echo "Step 5: Notarizing and stapling DMG..."
    NOTARY_EVIDENCE_DIR="$PROJECT_ROOT/build/notary-evidence" "$SCRIPT_DIR/notarize-and-staple.sh" "$DMG_PATH"
    echo ""
fi

if [ "$CREATE_UPDATES" = "1" ]; then
    "$SCRIPT_DIR/prepare-updates.sh"
fi

# Step 6: Summary
echo "=============================================="
echo "✅ Build and Package Complete!"
echo ""
echo "📦 Deliverables:"
echo "  - Application: ./build/Build/Products/Release/DiskHog.app"
echo "  - DMG Installer: $DMG_PATH"
echo ""
echo "📋 Next Steps:"
if [ "$RUN_NOTARIZATION" = "1" ]; then
    echo "  1. Run Gatekeeper validation:"
    echo "     spctl -a -vv -t open --context context:primary-signature \"$DMG_PATH\""
    echo "  2. Test the stapled DMG on a clean macOS account with Full Disk Access."
else
    echo "  1. Test the DMG locally."
    echo "  2. For distribution, rerun with --notarize and a Developer ID identity."
    echo "  3. See docs/BUILD_CONFIGURATION.md for signing and notarization setup."
fi
echo ""
