# DiskHog Build Configuration Guide

## Release Build Settings

This document describes the build configuration for DiskHog's Release builds.

### Compiler Optimizations

The Release configuration includes the following optimizations:

1. **Swift Optimization Level**: `-O` (Optimize for Speed)
   - Whole module optimization enabled
   - This is configured in the project's Release build settings

2. **Debug Information**: `dwarf-with-dsym`
   - Generates dSYM files for crash symbolication
   - Does not impact runtime performance

3. **Asset Catalog Optimization**: Enabled
   - Generates optimized asset symbols

### Code Signing Configuration

#### Development Signing
For local development and testing:
- **Code Sign Style**: Automatic
- **Code Sign Identity**: "-" (Ad-hoc signing for local testing)
- **Team**: None required for ad-hoc signing

#### Distribution Signing
For App Store or direct distribution:
1. Set `CODE_SIGN_STYLE` to `Manual`
2. Set `CODE_SIGN_IDENTITY` to your Developer ID Application certificate
3. Set `DEVELOPMENT_TEAM` to your Team ID
4. Enable notarization for distribution outside the App Store

### Hardened Runtime

Hardened Runtime is enabled through entitlements in `DiskHog.entitlements`:
- JIT compilation: Disabled
- Unsigned executable memory: Disabled
- DYLD environment variables: Disabled
- Library validation: Enabled

These settings enhance security and are required for notarization.

### Build Scripts

#### build-release.sh
Builds the application in Release configuration:
```bash
chmod +x build-release.sh
./build-release.sh
```

#### create-dmg.sh
Creates a DMG installer package:
```bash
chmod +x create-dmg.sh
./create-dmg.sh
```

### Build Process

1. **Clean Build**
   ```bash
   xcodebuild clean -project DiskHog.xcodeproj -scheme DiskHog -configuration Release
   ```

2. **Build Application**
   ```bash
   xcodebuild build \
       -project DiskHog.xcodeproj \
       -scheme DiskHog \
       -configuration Release \
       -derivedDataPath ./build
   ```

3. **Create DMG**
   ```bash
   ./create-dmg.sh
   ```

### Testing on Clean System

To test the application on a clean macOS system:

1. **Copy the DMG** to the test system
2. **Mount the DMG** by double-clicking
3. **Drag DiskHog.app** to Applications folder
4. **Launch the application** from Applications
5. **Grant permissions** when prompted:
   - Full Disk Access (System Settings > Privacy & Security)
6. **Verify functionality**:
   - Menu bar icon appears
   - Disk scanning works
   - Statistics display correctly
   - Snapshots are created and saved

### Distribution Checklist

Before distributing DiskHog:

- [ ] All tests pass (Unit, Integration, UI)
- [ ] Release build completes without warnings
- [ ] Application launches successfully
- [ ] All features work as expected
- [ ] Permissions are properly requested
- [ ] DMG is created successfully
- [ ] DMG installs correctly on clean system
- [ ] Application is code signed (for distribution)
- [ ] Application is notarized (for distribution outside App Store)
- [ ] Version number is updated in Info.plist
- [ ] Release notes are prepared

### Optimization Settings in Xcode

The following settings are configured in the Release build configuration:

**Project-Level Settings:**
- `SWIFT_COMPILATION_MODE = wholemodule`
- `SWIFT_OPTIMIZATION_LEVEL = -O`
- `GCC_OPTIMIZATION_LEVEL = s` (Optimize for size, or use `3` for speed)
- `ENABLE_NS_ASSERTIONS = NO`
- `DEBUG_INFORMATION_FORMAT = dwarf-with-dsym`
- `MTL_ENABLE_DEBUG_INFO = NO`
- `MTL_FAST_MATH = YES`

**Target-Level Settings:**
- `ENABLE_HARDENED_RUNTIME = YES` (Configured via entitlements)
- `CODE_SIGN_STYLE = Automatic` (Change to Manual for distribution)
- `ENABLE_PREVIEWS = YES` (SwiftUI previews)

### File Sizes

Expected file sizes:
- **Application Bundle**: ~2-5 MB
- **DMG Installer**: ~3-7 MB (compressed)

### Performance Considerations

Release builds include:
- Dead code elimination
- Function inlining
- Loop optimizations
- Constant propagation
- Tail call optimization

These optimizations significantly improve:
- Disk scanning speed
- UI responsiveness
- Memory usage
- Application launch time

### Troubleshooting

**Build Fails with Code Signing Error:**
- Ensure Xcode is configured with valid signing certificates
- For local testing, use ad-hoc signing (`CODE_SIGN_IDENTITY="-"`)

**DMG Creation Fails:**
- Ensure the application was built successfully first
- Check that you have write permissions in the current directory
- Verify sufficient disk space

**Application Won't Launch on Test System:**
- Check that the target system meets minimum requirements (macOS 13.0+)
- Verify code signing is valid
- For distribution, ensure the app is notarized

**Gatekeeper Blocks Application:**
- Right-click the app and select "Open" to bypass Gatekeeper
- For distribution, notarize the application with Apple
