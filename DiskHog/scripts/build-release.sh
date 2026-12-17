#!/bin/bash

# DiskHog Release Build Script
# This script builds the DiskHog application in Release configuration.
#
# Distribution signing:
#   DEVELOPER_ID_APPLICATION="Developer ID Application: Name (TEAMID)" ./scripts/build-release.sh
# Required for Developer ID signing:
#   DEVELOPMENT_TEAM="TEAMID"
#
# Without DEVELOPER_ID_APPLICATION, the script keeps using ad-hoc signing for local builds.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

APP_NAME="DiskHog"
APP_PATH="./build/Build/Products/Release/${APP_NAME}.app"
SIGNING_IDENTITY="${DEVELOPER_ID_APPLICATION:-}"
BUILD_NUMBER="${BUILD_NUMBER:-$(date +%y%m%d%H%M)}"

if ! python3 - "$BUILD_NUMBER" <<'PY'
from datetime import datetime
import re
import sys

value = sys.argv[1]
if not re.fullmatch(r'[1-9][0-9]{9}', value):
    sys.exit(1)
try:
    datetime.strptime(value, '%y%m%d%H%M')
except ValueError:
    sys.exit(1)
PY
then
    echo "❌ BUILD_NUMBER must be a valid 10-digit YYMMDDHHmm timestamp (got: $BUILD_NUMBER)"
    exit 1
fi
export BUILD_NUMBER

echo "🚀 Building DiskHog Release..."
echo "🕒 Build number (CFBundleVersion): $BUILD_NUMBER"

if [ -n "$SIGNING_IDENTITY" ]; then
    echo "🔐 Using Developer ID signing identity: $SIGNING_IDENTITY"
    if [ -n "${DEVELOPMENT_TEAM:-}" ]; then
        echo "👥 Using development team: $DEVELOPMENT_TEAM"
    fi
else
    SIGNING_IDENTITY="-"
    echo "⚠️  DEVELOPER_ID_APPLICATION is not set; using ad-hoc signing for local testing."
    echo "   This build is not suitable for distribution on other Macs."
fi

# Clean build folder
echo "🧹 Cleaning build folder..."
xcodebuild clean -project DiskHog.xcodeproj -scheme DiskHog -configuration Release -derivedDataPath ./build

	BUILD_ARGS=(
	    -project DiskHog.xcodeproj
	    -scheme DiskHog
	    -configuration Release
	    -derivedDataPath ./build
	    -destination "generic/platform=macOS"
	    -disableAutomaticPackageResolution
	    ENABLE_CODE_COVERAGE=NO
	    CLANG_COVERAGE_MAPPING=NO
	    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
	    BUILD_NUMBER="$BUILD_NUMBER"
	    CURRENT_PROJECT_VERSION="$BUILD_NUMBER"
	)

if [ "$SIGNING_IDENTITY" = "-" ]; then
    BUILD_ARGS+=(
        CODE_SIGN_IDENTITY="-"
        CODE_SIGN_STYLE=Automatic
    )
else
    BUILD_ARGS+=(
        CODE_SIGN_IDENTITY="$SIGNING_IDENTITY"
        CODE_SIGN_STYLE=Manual
        # Sign all nested code inside-out after building, in sign-sparkle.sh.
        CODE_SIGNING_ALLOWED=NO
    )

    if [ -n "${DEVELOPMENT_TEAM:-}" ]; then
        BUILD_ARGS+=(DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM")
    fi
fi

# Build the application.
echo "🔨 Building application..."
xcodebuild build "${BUILD_ARGS[@]}"

ACTUAL_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PATH/Contents/Info.plist")"
if [ "$ACTUAL_BUILD" != "$BUILD_NUMBER" ]; then
    echo "❌ Expected CFBundleVersion '$BUILD_NUMBER', found '$ACTUAL_BUILD'"
    exit 1
fi
echo "✅ Verified CFBundleVersion = $ACTUAL_BUILD"

if [ "$SIGNING_IDENTITY" != "-" ]; then
    "$SCRIPT_DIR/sign-sparkle.sh" "$APP_PATH"
fi

echo "🔎 Verifying application signature..."
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
codesign -dv --verbose=4 "$APP_PATH" 2>&1 | sed -n '1,12p'

echo "🔎 Verifying release entitlements..."
ENTITLEMENTS_PLIST="$(mktemp)"
trap 'rm -f "$ENTITLEMENTS_PLIST"' EXIT
codesign -d --entitlements :- "$APP_PATH" > "$ENTITLEMENTS_PLIST" 2>/dev/null

if GET_TASK_ALLOW="$(/usr/libexec/PlistBuddy -c "Print :com.apple.security.get-task-allow" "$ENTITLEMENTS_PLIST" 2>/dev/null)"; then
    if [ "$GET_TASK_ALLOW" = "true" ]; then
        echo "❌ Release app must not include com.apple.security.get-task-allow=true"
        exit 1
    fi
fi

echo "✅ Release entitlements do not allow task attachment"

echo "✅ Build completed successfully!"
echo "📦 Application location: $APP_PATH"
