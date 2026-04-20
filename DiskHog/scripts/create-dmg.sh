#!/bin/bash

# DiskHog DMG Creation Script
# This script creates a DMG installer for DiskHog

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

APP_NAME="DiskHog"
APP_PATH="./build/Build/Products/Release/${APP_NAME}.app"
DMG_NAME="${APP_NAME}-1.0.dmg"
VOLUME_NAME="${APP_NAME}"
DMG_TEMP="${APP_NAME}-temp.dmg"

echo "📦 Creating DMG installer for ${APP_NAME}..."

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
cp -R "$APP_PATH" "$TEMP_DIR/"

# Create Applications symlink
echo "🔗 Creating Applications symlink..."
ln -s /Applications "$TEMP_DIR/Applications"

# Calculate size needed
SIZE=$(du -sm "$TEMP_DIR" | awk '{print $1}')
SIZE=$((SIZE + 50))  # Add 50MB buffer

# Create temporary DMG
echo "💿 Creating temporary DMG..."
hdiutil create -srcfolder "$TEMP_DIR" \
    -volname "$VOLUME_NAME" \
    -fs HFS+ \
    -fsargs "-c c=64,a=16,e=16" \
    -format UDRW \
    -size ${SIZE}m \
    "$DMG_TEMP"

# Mount the temporary DMG
echo "📂 Mounting temporary DMG..."
MOUNT_DIR=$(hdiutil attach -readwrite -noverify -noautoopen "$DMG_TEMP" | grep Volumes | awk '{print $3}')

# Set DMG window properties (optional, requires AppleScript)
echo "🎨 Configuring DMG appearance..."
cat > /tmp/dmg_setup.applescript << 'EOF'
tell application "Finder"
    tell disk "DiskHog"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {400, 100, 900, 450}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 72
        set position of item "DiskHog.app" of container window to {125, 150}
        set position of item "Applications" of container window to {375, 150}
        close
        open
        update without registering applications
        delay 2
    end tell
end tell
EOF

# Run AppleScript (may fail if Finder automation not allowed, that's ok)
osascript /tmp/dmg_setup.applescript 2>/dev/null || echo "⚠️  Could not set DMG appearance (Finder automation may not be allowed)"

# Unmount
echo "💾 Finalizing DMG..."
hdiutil detach "$MOUNT_DIR" -quiet

# Convert to compressed read-only DMG
echo "🗜️  Compressing DMG..."
hdiutil convert "$DMG_TEMP" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -o "$DMG_NAME"

# Clean up
echo "🧹 Cleaning up..."
rm -f "$DMG_TEMP"
rm -rf "$TEMP_DIR"
rm -f /tmp/dmg_setup.applescript

echo "✅ DMG created successfully: $DMG_NAME"
echo "📊 DMG size: $(du -h "$DMG_NAME" | awk '{print $1}')"
