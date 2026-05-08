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
For direct distribution outside the App Store:
1. Install a `Developer ID Application` certificate in the login keychain.
2. Export `DEVELOPER_ID_APPLICATION` before running release scripts.
3. Optionally export `DEVELOPMENT_TEAM` if Xcode cannot infer the team.
4. Store Apple notary credentials in a keychain profile.
5. Build, sign, notarize, staple, and validate the DMG before release.

```bash
export DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (TEAMID)"
export DEVELOPMENT_TEAM="TEAMID"
```

### Hardened Runtime

Hardened Runtime is enabled through entitlements in `DiskHog.entitlements`:
- JIT compilation: Disabled
- Unsigned executable memory: Disabled
- DYLD environment variables: Disabled
- Library validation: Enabled

These settings enhance security and are required for notarization.

### Build Scripts

#### build-release.sh
Builds the application in Release configuration. Without `DEVELOPER_ID_APPLICATION`, it uses ad-hoc signing for local testing. With `DEVELOPER_ID_APPLICATION`, it uses Developer ID signing with timestamp and Hardened Runtime flags.
```bash
./DiskHog/scripts/build-release.sh
```

#### create-dmg.sh
Creates a DMG installer package. It signs the DMG when `DEVELOPER_ID_APPLICATION` is set. Use `SKIP_DMG_SIGN=1` only for local debugging.
```bash
./DiskHog/scripts/create-dmg.sh
```

#### notarize-and-staple.sh
Submits a signed DMG to Apple notarization, staples the ticket, validates it, and runs Gatekeeper validation:
```bash
./DiskHog/scripts/notarize-and-staple.sh ./DiskHog/DiskHog-1.0.dmg
```

#### build-and-package.sh
Runs verification, Release build, DMG packaging, and optional notarization:
```bash
./DiskHog/scripts/build-and-package.sh --yes
./DiskHog/scripts/build-and-package.sh --notarize --yes
```

### Release Process

One-time notary credential setup:

```bash
xcrun notarytool store-credentials "DiskHogNotary" \
  --apple-id "apple-id@example.com" \
  --team-id "TEAMID" \
  --password "app-specific-password"
```

Verify the stored profile:

```bash
xcrun notarytool history --keychain-profile DiskHogNotary
```

Build a local-only Release DMG:

```bash
./DiskHog/scripts/build-and-package.sh --yes
```

Build a distribution DMG:

```bash
export DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (TEAMID)"
export DEVELOPMENT_TEAM="TEAMID"
export NOTARY_PROFILE="DiskHogNotary"
./DiskHog/scripts/build-and-package.sh --notarize --yes
```

Final Gatekeeper check:

```bash
spctl -a -vv -t open --context context:primary-signature ./DiskHog/DiskHog-1.0.dmg
```

Expected distribution result: `accepted` with `source=Notarized Developer ID`.

### Build Process

1. **Clean Build**
   ```bash
   xcodebuild clean -project DiskHog/DiskHog.xcodeproj -scheme DiskHog -configuration Release
   ```

2. **Build Application**
   ```bash
   xcodebuild build \
       -project DiskHog/DiskHog.xcodeproj \
       -scheme DiskHog \
       -configuration Release \
       -derivedDataPath ./DiskHog/build
   ```

3. **Create DMG**
   ```bash
   ./DiskHog/scripts/create-dmg.sh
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
- [ ] DMG is created successfully at `./DiskHog/DiskHog-1.0.dmg`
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
