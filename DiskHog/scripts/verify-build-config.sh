#!/bin/bash

# DiskHog Build Configuration Verification Script
# This script verifies that the Release build configuration is properly set

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

echo "🔍 Verifying DiskHog Build Configuration..."
echo ""

PROJECT_FILE="DiskHog.xcodeproj/project.pbxproj"
FAILURES=0

# Check if project file exists
if [ ! -f "$PROJECT_FILE" ]; then
    echo "❌ Error: Project file not found at $PROJECT_FILE"
    exit 1
fi

echo "✅ Project file found"
echo ""

# Load effective Release build settings from Xcode so this script checks the
# values that will actually be used for distribution builds.
echo "📋 Loading effective Release build settings..."
BUILD_SETTINGS="$(xcodebuild \
    -project DiskHog.xcodeproj \
    -target DiskHog \
    -configuration Release \
    -showBuildSettings)"
echo "✅ Release build settings loaded"
echo ""

setting_value() {
    local setting_name=$1

    awk -F' = ' -v key="$setting_name" '
        $1 ~ "^[[:space:]]*" key "$" {
            print $2
            exit
        }
    ' <<< "$BUILD_SETTINGS"
}

check_setting() {
    local setting_name=$1
    local expected_value=$2
    local actual_value

    actual_value="$(setting_value "$setting_name")"

    if [ "$actual_value" = "$expected_value" ]; then
        echo "✅ $setting_name = $actual_value"
    else
        echo "❌ $setting_name expected '$expected_value' but found '${actual_value:-<unset>}'"
        FAILURES=$((FAILURES + 1))
    fi
}

check_file() {
    local file=$1

    if [ -e "$file" ]; then
        echo "✅ $file exists"
    else
        echo "❌ $file not found"
        FAILURES=$((FAILURES + 1))
    fi
}

check_executable() {
    local file=$1

    if [ -x "$file" ]; then
        echo "✅ $file is executable"
    elif [ -f "$file" ]; then
        echo "❌ $file exists but is not executable"
        FAILURES=$((FAILURES + 1))
    else
        echo "❌ $file not found"
        FAILURES=$((FAILURES + 1))
    fi
}

echo "📋 Release Configuration Settings:"
echo ""

# Check key optimization settings
check_setting "SWIFT_COMPILATION_MODE" "wholemodule"
check_setting "SWIFT_OPTIMIZATION_LEVEL" "-O"
check_setting "DEBUG_INFORMATION_FORMAT" "dwarf-with-dsym"
check_setting "ENABLE_NS_ASSERTIONS" "NO"
check_setting "MTL_FAST_MATH" "YES"
check_setting "DEAD_CODE_STRIPPING" "YES"
check_setting "ENABLE_CODE_COVERAGE" "NO"
check_setting "CLANG_COVERAGE_MAPPING" "NO"
check_setting "STRIP_SWIFT_SYMBOLS" "YES"
check_setting "ONLY_ACTIVE_ARCH" "NO"
check_setting "VALIDATE_PRODUCT" "YES"
check_setting "INFOPLIST_PREPROCESS" "YES"

echo ""
echo "📋 Code Signing Settings:"
echo ""

check_setting "ENABLE_HARDENED_RUNTIME" "YES"
check_setting "CODE_SIGN_ENTITLEMENTS" "DiskHog/DiskHog.entitlements"
check_setting "CODE_SIGN_INJECT_BASE_ENTITLEMENTS" "NO"

# Check entitlements file
if [ -f "DiskHog/DiskHog.entitlements" ]; then
    echo "✅ Entitlements file found"
    
    # Check for Hardened Runtime entitlements
    if grep -q "com.apple.security.cs.allow-jit" "DiskHog/DiskHog.entitlements"; then
        echo "  ✅ Hardened Runtime entitlements configured"
    else
        echo "  ❌ Hardened Runtime entitlements may be incomplete"
        FAILURES=$((FAILURES + 1))
    fi
else
    echo "❌ Entitlements file not found"
    FAILURES=$((FAILURES + 1))
fi

echo ""
echo "📋 Build Scripts:"
echo ""

# Check if build scripts exist and are executable
check_executable "scripts/build-release.sh"
check_executable "scripts/create-dmg.sh"
check_executable "scripts/notarize-and-staple.sh"
check_executable "scripts/build-and-package.sh"
check_executable "scripts/smoke-launch.sh"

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
    check_file "$file"
done

echo ""
echo "📋 Deployment Target:"
echo ""

# Check deployment target
check_setting "MACOSX_DEPLOYMENT_TARGET" "13.0"

echo ""
echo "🎯 Verification Summary:"
echo ""

if [ "$FAILURES" -gt 0 ]; then
    echo "❌ Build configuration verification failed with $FAILURES issue(s)."
    exit 1
fi

echo "✅ Build configuration has been verified."
echo ""
echo "To build the Release version:"
echo "  1. Run: ./DiskHog/scripts/build-release.sh"
echo "  2. Create DMG: ./DiskHog/scripts/create-dmg.sh"
echo "  3. Distribution package: ./DiskHog/scripts/build-and-package.sh --notarize --yes"
echo ""
