#!/bin/bash

# DiskHog Complete Build and Package Script
# This script performs the complete build and packaging process

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

echo "🚀 DiskHog Complete Build and Package Process"
echo "=============================================="
echo ""

# Step 1: Verify configuration
echo "Step 1: Verifying build configuration..."
"$SCRIPT_DIR/verify-build-config.sh"
echo ""

# Ask user to continue
read -p "Continue with build? (y/n) " -n 1 -r
echo ""
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Build cancelled."
    exit 0
fi

# Step 2: Build release
echo ""
echo "Step 2: Building release..."
"$SCRIPT_DIR/build-release.sh"
echo ""

# Step 3: Create DMG
echo ""
echo "Step 3: Creating DMG installer..."
"$SCRIPT_DIR/create-dmg.sh"
echo ""

# Step 4: Summary
echo "=============================================="
echo "✅ Build and Package Complete!"
echo ""
echo "📦 Deliverables:"
echo "  - Application: ./build/Build/Products/Release/DiskHog.app"
echo "  - DMG Installer: ./DiskHog-1.0.dmg"
echo ""
echo "📋 Next Steps:"
echo "  1. Test the DMG on a clean macOS system"
echo "  2. Follow the testing guide in TESTING_GUIDE.md"
echo "  3. If all tests pass, the build is ready for distribution"
echo ""
echo "📄 For distribution outside development:"
echo "  - Configure code signing with your Developer ID"
echo "  - Notarize the application with Apple"
echo "  - See BUILD_CONFIGURATION.md for details"
echo ""
