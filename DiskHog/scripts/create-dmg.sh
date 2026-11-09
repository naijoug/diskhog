#!/bin/bash

# DiskHog DMG Creation Script
# This script creates a DMG installer for DiskHog.
#
# Distribution signing:
#   DEVELOPER_ID_APPLICATION="Developer ID Application: Name (TEAMID)" ./scripts/create-dmg.sh
#
# Local unsigned DMG:
#   SKIP_DMG_SIGN=1 ./scripts/create-dmg.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

APP_NAME="DiskHog"
APP_PATH="./build/Build/Products/Release/${APP_NAME}.app"
APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")"
DMG_NAME="${APP_NAME}-${APP_VERSION}.dmg"
VOLUME_NAME="${APP_NAME}"
DMG_TEMP="${APP_NAME}-temp.dmg"
SIGNING_IDENTITY="${DEVELOPER_ID_APPLICATION:-}"
SKIP_DMG_SIGN="${SKIP_DMG_SIGN:-0}"
REQUIRE_DMG_SIGN="${REQUIRE_DMG_SIGN:-0}"
TEMP_DIR=""
DMG_SCRIPT=""
MOUNT_DIR=""

cleanup() {
    if [ -n "$MOUNT_DIR" ]; then
        hdiutil detach "$MOUNT_DIR" -quiet >/dev/null 2>&1 || true
        rmdir "$MOUNT_DIR" 2>/dev/null || true
    fi

    if [ -n "$TEMP_DIR" ] && [ -d "$TEMP_DIR" ]; then
        rm -rf "$TEMP_DIR"
    fi

    if [ -n "$DMG_SCRIPT" ] && [ -f "$DMG_SCRIPT" ]; then
        rm -f "$DMG_SCRIPT"
    fi
}
trap cleanup EXIT

echo "📦 Creating DMG installer for ${APP_NAME}..."

if [ "$REQUIRE_DMG_SIGN" = "1" ] && { [ -z "$SIGNING_IDENTITY" ] || [ "$SKIP_DMG_SIGN" = "1" ]; }; then
    echo "Distribution requires a signed DMG; refusing SKIP_DMG_SIGN."
    exit 1
fi

if [ -z "$SIGNING_IDENTITY" ] && [ "$SKIP_DMG_SIGN" != "1" ]; then
    if [ "$REQUIRE_DMG_SIGN" = "1" ]; then
        echo "❌ Error: DEVELOPER_ID_APPLICATION is required for this packaging run."
        echo "Set DEVELOPER_ID_APPLICATION or rerun with SKIP_DMG_SIGN=1 for local debugging."
        exit 1
    fi

    echo "⚠️  DEVELOPER_ID_APPLICATION is not set; the DMG will not be signed."
    echo "   Set SKIP_DMG_SIGN=1 to acknowledge this for local-only packaging."
fi

# Check if app exists
if [ ! -d "$APP_PATH" ]; then
    echo "❌ Error: Application not found at $APP_PATH"
    echo "Please run build-release.sh first"
    exit 1
fi

# Create temporary directory
TEMP_DIR=$(mktemp -d)
echo "📁 Using temporary directory: $TEMP_DIR"

# Copy app to temp directory
echo "📋 Copying application..."
ditto "$APP_PATH" "$TEMP_DIR/${APP_NAME}.app"

# Create Applications symlink
echo "🔗 Creating Applications symlink..."
ln -s /Applications "$TEMP_DIR/Applications"

# Calculate size needed
SIZE=$(du -sm "$TEMP_DIR" | awk '{print $1}')
SIZE=$((SIZE + 50))  # Add 50MB buffer

# Create temporary DMG
echo "💿 Creating temporary DMG..."
rm -f "$DMG_TEMP" "$DMG_NAME"
hdiutil create -srcfolder "$TEMP_DIR" \
    -volname "$VOLUME_NAME" \
    -fs HFS+ \
    -fsargs "-c c=64,a=16,e=16" \
    -format UDRW \
    -size ${SIZE}m \
    "$DMG_TEMP"

# Mount the temporary DMG
echo "📂 Mounting temporary DMG..."
MOUNT_DIR=$(mktemp -d "${TMPDIR:-/tmp}/diskhog-mount.XXXXXX")
hdiutil attach -readwrite -noverify -noautoopen -mountpoint "$MOUNT_DIR" "$DMG_TEMP"

# Set DMG window properties (optional, requires AppleScript)
echo "🎨 Configuring DMG appearance..."
DMG_SCRIPT=$(mktemp /tmp/diskhog_dmg_setup.XXXXXX.applescript)
cat > "$DMG_SCRIPT" << 'EOF'
on run argv
    set imageFolder to POSIX file (item 1 of argv) as alias
    tell application "Finder"
        open imageFolder
        set imageWindow to container window of imageFolder
        set current view of imageWindow to icon view
        set toolbar visible of imageWindow to false
        set statusbar visible of imageWindow to false
        set the bounds of imageWindow to {400, 100, 900, 450}
        set viewOptions to the icon view options of imageWindow
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 72
        set position of item "DiskHog.app" of imageFolder to {125, 150}
        set position of item "Applications" of imageFolder to {375, 150}
        close imageWindow
        open imageFolder
        update imageFolder without registering applications
        delay 2
    end tell
end run
EOF

# Run AppleScript (may fail if Finder automation not allowed, that's ok)
if [ "${CONFIGURE_DMG_FINDER:-0}" = 1 ]; then
    osascript "$DMG_SCRIPT" "$MOUNT_DIR" 2>/dev/null || echo "Finder appearance configuration skipped"
fi

# Unmount
echo "💾 Finalizing DMG..."
hdiutil detach "$MOUNT_DIR" -quiet
rmdir "$MOUNT_DIR"
MOUNT_DIR=""

# Convert to compressed read-only DMG
echo "🗜️  Compressing DMG..."
hdiutil convert "$DMG_TEMP" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -o "$DMG_NAME"

# Clean up
echo "🧹 Cleaning up..."
rm -f "$DMG_TEMP"

if [ -n "$SIGNING_IDENTITY" ] && [ "$SKIP_DMG_SIGN" != "1" ]; then
    echo "🔐 Signing DMG with Developer ID..."
    codesign --sign "$SIGNING_IDENTITY" --timestamp "$DMG_NAME"
    codesign -dv "$DMG_NAME" 2>&1 | sed -n '1,12p'
else
    echo "⚠️  DMG signing skipped. This artifact is for local testing only."
fi

echo "✅ DMG created successfully: $DMG_NAME"
echo "📊 DMG size: $(du -h "$DMG_NAME" | awk '{print $1}')"
