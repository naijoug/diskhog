# DiskHog Build Configuration Guide

This is the maintained reference for build settings, signing credentials, and the release process. Run commands from the repository root. For local packaging and troubleshooting, see [Build and Packaging](./BUILD_README.md).

## Release Build Settings

This document describes the build configuration for DiskHog's Release builds.

### Compiler Optimizations

The Release configuration includes the following optimizations:

1. **Swift Optimization Level**: `-O` (Optimize for Speed)
   - Whole module optimization enabled
   - This is configured in the project's Release build settings and enforced by `verify-build-config.sh`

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
3. Export `DEVELOPMENT_TEAM` so the nested-code signing verifier can enforce the intended team.
4. Store Apple notary credentials in a keychain profile.
5. Build, sign, notarize, staple, and validate the DMG before release.

```bash
export DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (TEAMID)"
export DEVELOPMENT_TEAM="TEAMID"
```

### Hardened Runtime

Hardened Runtime is enabled in the app target's Release build settings and constrained through `DiskHog.entitlements`:
- JIT compilation: Disabled
- Unsigned executable memory: Disabled
- DYLD environment variables: Disabled
- Library validation: Enabled
- Xcode base entitlement injection: Disabled for Release, so `get-task-allow` is not added to distribution builds

These settings enhance security and are required for notarization.

### Build Scripts

#### build-release.sh
Builds the application in Release configuration. Without `DEVELOPER_ID_APPLICATION`, it uses ad-hoc signing for local testing. With `DEVELOPER_ID_APPLICATION`, it uses Developer ID signing with timestamp and Hardened Runtime flags.
```bash
./DiskHog/scripts/build-release.sh
```

#### smoke-launch.sh
Launches the built app outside XCTest, keeps it alive briefly, and fails if the app exits during startup. Run it after `build-release.sh`:
```bash
./DiskHog/scripts/smoke-launch.sh
```

#### create-dmg.sh
Creates a DMG installer package. It signs the DMG when `DEVELOPER_ID_APPLICATION` is set. Use `SKIP_DMG_SIGN=1` only for local debugging.
```bash
./DiskHog/scripts/create-dmg.sh
```

#### notarize-and-staple.sh
Submits a signed app or DMG to Apple, checks for `Accepted`, staples and validates the ticket, and runs Gatekeeper. If Apple rejects the submission, the script attempts to save `notary.log.json` to the reported evidence folder. To submit a signed DMG separately, run the following from the repository root.
```bash
version=$(plutil -extract CFBundleShortVersionString raw DiskHog/build/Build/Products/Release/DiskHog.app/Contents/Info.plist)
./DiskHog/scripts/notarize-and-staple.sh "./DiskHog/DiskHog-$version.dmg"
```

#### build-and-package.sh
Runs verification, Release build, app startup smoke test, DMG packaging, and optional notarization. With `--notarize`, it first verifies that the Developer ID signing identity and `NOTARY_PROFILE` keychain profile are available, so missing credentials fail before the build starts. Set `SKIP_SMOKE_LAUNCH=1` only when running in an environment that cannot launch macOS apps:
```bash
./DiskHog/scripts/build-and-package.sh --yes
./DiskHog/scripts/build-and-package.sh --notarize --yes
```

### Release Process

For the configured DiskHog/Loom Keychain workflow and signed automatic updates, use `./DiskHog/scripts/release.sh` (or `--draft` to upload a verified candidate). See [Automatic Updates](./AUTO_UPDATES.md). This does not publish a stable Release. The generic credential setup below remains available for another explicitly authorized build machine.

`CFBundleShortVersionString` comes from app-target `MARKETING_VERSION`, while `CFBundleVersion` is automatically stamped at build time as a 10-digit local timestamp `YYMMDDHHmm` (last two digits of year + month/day/hour/minute, e.g. `2612062321`; `build-release.sh` also accepts an explicit `BUILD_NUMBER` override). DMG names now use the actual built version, rather than a fixed `1.0`. The notarization helper accepts an explicit `.app` or `.dmg` path and preserves submission evidence. The all-in-one notarized build staples the app before packaging and then notarizes/staples the DMG.


Use the distribution steps when preparing a signed, notarized release. `--yes` skips the script's continuation prompt; `--notarize` performs the Apple submission. A successful script run still needs the [clean-account checks](./DISTRIBUTION_CHECKLIST.md#clean-account-verification) before release readiness is recorded.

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

The full release command runs the same profile check before building. If this command fails, the DMG cannot pass Gatekeeper for public distribution.

Build a local-only Release DMG:

```bash
./DiskHog/scripts/build-and-package.sh --yes
```

Run a local startup smoke test:

```bash
./DiskHog/scripts/smoke-launch.sh
```

The all-in-one packaging command already runs this smoke test. Run it separately when checking an existing build. Its UI-test flag selects in-memory storage and disables the scheduler; production storage and Full Disk Access need separate validation. See [Test Isolation](./TESTING_GUIDE.md#test-isolation).

Build a distribution DMG:

```bash
export DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (TEAMID)"
export DEVELOPMENT_TEAM="TEAMID"
export NOTARY_PROFILE="DiskHogNotary"
./DiskHog/scripts/build-and-package.sh --notarize --yes
```

Final Gatekeeper check:

```bash
version=$(plutil -extract CFBundleShortVersionString raw DiskHog/build/Build/Products/Release/DiskHog.app/Contents/Info.plist)
spctl -a -vv -t open --context context:primary-signature "./DiskHog/DiskHog-$version.dmg"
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
- [ ] Application launches successfully, including `./DiskHog/scripts/smoke-launch.sh`
- [ ] All features work as expected
- [ ] Permissions are properly requested
- [ ] DMG is created successfully at `./DiskHog/DiskHog-<version>.dmg`
- [ ] DMG installs correctly on clean system
- [ ] Application is code signed (for distribution)
- [ ] Application is notarized (for distribution outside App Store)
- [ ] The built Info.plist matches the app target's marketing version and build number
- [ ] Release notes are prepared

### Optimization Settings in Xcode

The following settings are configured in the Release build configuration:

**Project-Level Settings:**
- `SWIFT_COMPILATION_MODE = wholemodule`
- `SWIFT_OPTIMIZATION_LEVEL = -O`
- `GCC_OPTIMIZATION_LEVEL = s` (Optimize for size, or use `3` for speed)
- `ENABLE_NS_ASSERTIONS = NO`
- `DEBUG_INFORMATION_FORMAT = dwarf-with-dsym`
- `ENABLE_CODE_COVERAGE = NO`
- `CLANG_COVERAGE_MAPPING = NO`
- `MTL_ENABLE_DEBUG_INFO = NO`
- `MTL_FAST_MATH = YES`

**Target-Level Settings:**
- `ENABLE_HARDENED_RUNTIME = YES` (Configured via entitlements)
- `CLANG_COVERAGE_MAPPING = NO`
- `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO`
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
