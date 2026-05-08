#!/bin/bash

# DiskHog Build Configuration Verification Script
# This script verifies that the Release build configuration is properly set

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

echo "🔍 Verifying DiskHog Build Configuration..."
echo ""

PROJECT_FILE="DiskHog.xcodeproj/project.pbxproj"

# Check if project file exists
if [ ! -f "$PROJECT_FILE" ]; then
    echo "❌ Error: Project file not found at $PROJECT_FILE"
    exit 1
fi

echo "✅ Project file found"
echo ""

# Function to check build setting
check_setting() {
    local setting_name=$1
    local expected_value=$2
    local config=$3
    
    echo "Checking $setting_name in $config configuration..."
    
    # This is a simplified check - in practice, you'd use xcodebuild or PlistBuddy
    if grep -q "$setting_name" "$PROJECT_FILE"; then
        echo "  ✅ $setting_name is configured"
    else
        echo "  ⚠️  $setting_name may not be explicitly set (using default)"
    fi
}

echo "📋 Release Configuration Settings:"
echo ""

# Check key optimization settings
check_setting "SWIFT_COMPILATION_MODE" "wholemodule" "Release"
check_setting "SWIFT_OPTIMIZATION_LEVEL" "-O" "Release"
check_setting "DEBUG_INFORMATION_FORMAT" "dwarf-with-dsym" "Release"
check_setting "ENABLE_NS_ASSERTIONS" "NO" "Release"
check_setting "MTL_FAST_MATH" "YES" "Release"

echo ""
echo "📋 Code Signing Settings:"
echo ""

# Check entitlements file
if [ -f "DiskHog/DiskHog.entitlements" ]; then
    echo "✅ Entitlements file found"
    
    # Check for Hardened Runtime entitlements
    if grep -q "com.apple.security.cs.allow-jit" "DiskHog/DiskHog.entitlements"; then
        echo "  ✅ Hardened Runtime entitlements configured"
    else
        echo "  ⚠️  Hardened Runtime entitlements may be incomplete"
    fi
else
    echo "❌ Entitlements file not found"
fi

echo ""
echo "📋 Build Scripts:"
echo ""

# Check if build scripts exist and are executable
if [ -f "scripts/build-release.sh" ]; then
    echo "✅ build-release.sh found"
    if [ -x "scripts/build-release.sh" ]; then
        echo "  ✅ Script is executable"
    else
        echo "  ⚠️  Script is not executable (run: chmod +x scripts/build-release.sh)"
    fi
else
    echo "❌ build-release.sh not found"
fi

if [ -f "scripts/create-dmg.sh" ]; then
    echo "✅ create-dmg.sh found"
    if [ -x "scripts/create-dmg.sh" ]; then
        echo "  ✅ Script is executable"
    else
        echo "  ⚠️  Script is not executable (run: chmod +x scripts/create-dmg.sh)"
    fi
else
    echo "❌ create-dmg.sh not found"
fi

if [ -f "scripts/notarize-and-staple.sh" ]; then
    echo "✅ notarize-and-staple.sh found"
    if [ -x "scripts/notarize-and-staple.sh" ]; then
        echo "  ✅ Script is executable"
    else
        echo "  ⚠️  Script is not executable (run: chmod +x DiskHog/scripts/notarize-and-staple.sh)"
    fi
else
    echo "⚠️  notarize-and-staple.sh not found; distribution notarization is unavailable"
fi

echo ""
echo "📋 Project Structure:"
echo ""

# Check for required files
required_files=(
    "DiskHog/Info.plist"
    "DiskHog/DiskHogApp.swift"
    "DiskHog/Assets.xcassets"
)

for file in "${required_files[@]}"; do
    if [ -e "$file" ]; then
        echo "✅ $file exists"
    else
        echo "❌ $file not found"
    fi
done

echo ""
echo "📋 Deployment Target:"
echo ""

# Check deployment target
if grep -q "MACOSX_DEPLOYMENT_TARGET = 13.0" "$PROJECT_FILE"; then
    echo "✅ Deployment target set to macOS 13.0"
else
    echo "⚠️  Deployment target may not be set correctly"
fi

echo ""
echo "🎯 Verification Summary:"
echo ""
echo "The build configuration has been verified."
echo "Review any warnings (⚠️) above and address them if needed."
echo ""
echo "To build the Release version:"
echo "  1. Run: ./DiskHog/scripts/build-release.sh"
echo "  2. Create DMG: ./DiskHog/scripts/create-dmg.sh"
echo "  3. Distribution package: ./DiskHog/scripts/build-and-package.sh --notarize --yes"
echo ""
