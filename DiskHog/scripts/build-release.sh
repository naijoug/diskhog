#!/bin/bash

# DiskHog Release Build Script
# This script builds the DiskHog application in Release configuration

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

echo "🚀 Building DiskHog Release..."

# Clean build folder
echo "🧹 Cleaning build folder..."
xcodebuild clean -project DiskHog.xcodeproj -scheme DiskHog -configuration Release

# Build the application
echo "🔨 Building application..."
xcodebuild build \
    -project DiskHog.xcodeproj \
    -scheme DiskHog \
    -configuration Release \
    -derivedDataPath ./build \
    CODE_SIGN_IDENTITY="-" \
    CODE_SIGN_STYLE=Automatic

echo "✅ Build completed successfully!"
echo "📦 Application location: ./build/Build/Products/Release/DiskHog.app"
