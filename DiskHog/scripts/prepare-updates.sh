#!/bin/bash
# Create a signed Sparkle feed and a notarized, universal update archive.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REPOSITORY="${DISKHOG_RELEASE_REPOSITORY:-naijoug/diskhog}"
ACCOUNT="${SPARKLE_KEY_ACCOUNT:-com.diskhog.DiskHog}"
SPARKLE_BIN="${SPARKLE_BIN:-$PROJECT_ROOT/build/SourcePackages/artifacts/sparkle/Sparkle/bin}"
if [ ! -x "$SPARKLE_BIN/generate_appcast" ]; then
    xcodebuild -resolvePackageDependencies -project "$PROJECT_ROOT/DiskHog.xcodeproj" \
        -scheme DiskHog -derivedDataPath "$PROJECT_ROOT/build" -onlyUsePackageVersionsFromResolvedFile
fi
for tool in generate_keys generate_appcast sign_update; do
    [ -x "$SPARKLE_BIN/$tool" ] || { echo "Missing Sparkle tool: $SPARKLE_BIN/$tool"; exit 1; }
done
EXPECTED_KEY="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$PROJECT_ROOT/DiskHog/Info.plist")"
ACTUAL_KEY="$("$SPARKLE_BIN/generate_keys" --account "$ACCOUNT" -p)"
[ "$EXPECTED_KEY" = "$ACTUAL_KEY" ] || { echo 'Sparkle key does not match the client public key'; exit 1; }
EXPECTED_FEED="https://github.com/$REPOSITORY/releases/latest/download/appcast.xml"
ACTUAL_FEED="$(/usr/libexec/PlistBuddy -c 'Print :SUFeedURL' "$PROJECT_ROOT/DiskHog/Info.plist")"
[ "$EXPECTED_FEED" = "$ACTUAL_FEED" ] || { echo 'Release repository does not match the client feed'; exit 1; }
if [ "${1:-}" = --preflight ]; then echo 'Sparkle key and feed preflight passed'; exit 0; fi
[ "$#" = 0 ] || { echo 'Usage: prepare-updates.sh [--preflight]'; exit 1; }
APP="$PROJECT_ROOT/build/Build/Products/Release/DiskHog.app"
PLIST="$APP/Contents/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST")"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Stable releases require X.Y.Z'; exit 1; }
python3 - "$BUILD" <<'PY' || { echo 'Build must be a valid 10-digit YYMMDDHHmm timestamp'; exit 1; }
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
[ "$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$PLIST")" = "$EXPECTED_KEY" ] || exit 1
[ "$(/usr/libexec/PlistBuddy -c 'Print :SUFeedURL' "$PLIST")" = "$EXPECTED_FEED" ] || exit 1
DMG="$PROJECT_ROOT/DiskHog-$VERSION.dmg"
codesign --verify --deep --strict "$APP"
TEAM="$(codesign -dv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
[ "$TEAM" = "${DEVELOPMENT_TEAM:?Set DEVELOPMENT_TEAM for update packaging}" ] || { echo 'Unexpected signing team'; exit 1; }
xcrun stapler validate "$APP"
xcrun stapler validate "$DMG"
spctl -a -t execute "$APP"
spctl -a -t open --context context:primary-signature "$DMG"
ARCHS=" $(lipo -archs "$APP/Contents/MacOS/DiskHog") "
[[ "$ARCHS" == *" arm64 "* && "$ARCHS" == *" x86_64 "* ]] || { echo 'Binary must contain arm64 and x86_64'; exit 1; }
mkdir -p "$PROJECT_ROOT/dist"
OUTPUT="$(mktemp -d "$PROJECT_ROOT/dist/DiskHog-$VERSION-$BUILD.XXXXXX")"
# Keep failed outputs for diagnosis; only point current at a fully verified result.
ARCHIVE="DiskHog-$VERSION.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUTPUT/$ARCHIVE"
NOTES="$PROJECT_ROOT/docs/releases/$VERSION.md"
[ -f "$NOTES" ] || { echo "Missing release notes: $NOTES"; exit 1; }
cp "$NOTES" "$OUTPUT/DiskHog-$VERSION.md"
"$SPARKLE_BIN/generate_appcast" --account "$ACCOUNT" --maximum-deltas 0 \
    --embed-release-notes --download-url-prefix "https://github.com/$REPOSITORY/releases/download/v$VERSION/" \
    -o "$OUTPUT/appcast.xml" "$OUTPUT"
"$SPARKLE_BIN/sign_update" --account "$ACCOUNT" --verify "$OUTPUT/appcast.xml"
SIGNATURE="$(python3 - "$OUTPUT/appcast.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1])
print(root.find('./channel/item/enclosure').get('{http://www.andymatuschak.org/xml-namespaces/sparkle}edSignature'))
PY
)"
"$SPARKLE_BIN/sign_update" --account "$ACCOUNT" --verify "$OUTPUT/$ARCHIVE" "$SIGNATURE"
cp "$DMG" "$OUTPUT/"
cp "$NOTES" "$OUTPUT/RELEASE_NOTES.md"
python3 "$SCRIPT_DIR/release-assets.py" record "$OUTPUT" "$APP"
python3 "$SCRIPT_DIR/release-assets.py" verify "$OUTPUT"
python3 - "$OUTPUT" "$PROJECT_ROOT/dist/current" <<'PY'
import os, sys
link = sys.argv[2] + '.tmp'
if os.path.lexists(link): os.unlink(link)
os.symlink(os.path.basename(sys.argv[1]), link)
os.replace(link, sys.argv[2])
PY
echo "Signed update candidate: $OUTPUT"
