# DiskHog Build and Packaging

This directory contains scripts and documentation for building and packaging DiskHog for distribution.

## Quick Start

To build and package DiskHog in one command:

```bash
./build-and-package.sh
```

This will:
1. Verify the build configuration
2. Build the Release version
3. Create a DMG installer

## Individual Scripts

### verify-build-config.sh
Verifies that the Xcode project is properly configured for Release builds.

```bash
./verify-build-config.sh
```

### build-release.sh
Builds the application in Release configuration with optimizations enabled.

```bash
./build-release.sh
```

Output: `./build/Build/Products/Release/DiskHog.app`

### create-dmg.sh
Creates a DMG installer from the built application.

```bash
./create-dmg.sh
```

Output: `./DiskHog-1.0.dmg`

## Build Configuration

### Compiler Optimizations

The Release build includes:
- **Swift Optimization**: `-O` (whole module optimization)
- **Dead Code Elimination**: Enabled
- **Function Inlining**: Enabled
- **Debug Assertions**: Disabled
- **Debug Info**: dSYM files generated for crash reports

### Hardened Runtime

Hardened Runtime is enabled with the following security features:
- JIT compilation disabled
- Unsigned executable memory disabled
- DYLD environment variables disabled
- Library validation enabled

These settings are configured in `DiskHog/DiskHog.entitlements`.

### Code Signing

#### For Local Testing
The build scripts use ad-hoc signing (`CODE_SIGN_IDENTITY="-"`), which allows:
- Running on your development machine
- Testing functionality
- Creating DMG installers

**Note**: Ad-hoc signed apps cannot be distributed to other users.

#### For Distribution
To distribute DiskHog to other users:

1. **Get a Developer ID Certificate**
   - Enroll in the Apple Developer Program
   - Create a Developer ID Application certificate
   - Install it in your Keychain

2. **Update Build Script**
   Edit `build-release.sh` and change:
   ```bash
   CODE_SIGN_IDENTITY="-"
   ```
   to:
   ```bash
   CODE_SIGN_IDENTITY="Developer ID Application: Your Name (TEAM_ID)"
   ```

3. **Notarize the Application**
   ```bash
   # Submit for notarization
   xcrun notarytool submit DiskHog-1.0.dmg \
       --apple-id "your@email.com" \
       --team-id "TEAM_ID" \
       --password "app-specific-password"
   
   # Staple the notarization ticket
   xcrun stapler staple DiskHog-1.0.dmg
   ```

## Testing

After building, test the application using the comprehensive testing guide:

```bash
open TESTING_GUIDE.md
```

### Quick Test

1. Mount the DMG: `open DiskHog-1.0.dmg`
2. Drag DiskHog.app to Applications
3. Launch from Applications folder
4. Verify basic functionality

### Full Test

Follow all tests in `TESTING_GUIDE.md` on a clean macOS system.

## Build Requirements

- macOS 13.0 or later
- Xcode 15.0 or later
- Command Line Tools installed
- Sufficient disk space (~500MB for build artifacts)

## Build Artifacts

After a successful build, you'll have:

```
DiskHog/
├── build/
│   └── Build/
│       └── Products/
│           └── Release/
│               └── DiskHog.app          # Built application
└── DiskHog-1.0.dmg                      # DMG installer
```

## Troubleshooting

### Build Fails

**Error: "xcodebuild: command not found"**
- Install Xcode Command Line Tools: `xcode-select --install`

**Error: "Code signing failed"**
- For local testing, ensure `CODE_SIGN_IDENTITY="-"` is set
- For distribution, verify your certificate is installed

**Error: "No such file or directory"**
- Ensure you're running scripts from the DiskHog directory
- Check that all source files are present

### DMG Creation Fails

**Error: "Application not found"**
- Run `build-release.sh` first
- Verify the app exists at `./build/Build/Products/Release/DiskHog.app`

**Error: "hdiutil: create failed"**
- Check available disk space
- Ensure you have write permissions
- Try removing old build artifacts: `rm -rf build DiskHog-*.dmg`

**Error: "Resource busy"**
- A previous DMG may still be mounted
- Unmount it: `hdiutil detach /Volumes/DiskHog`

### Application Won't Launch

**Error: "DiskHog is damaged and can't be opened"**
- This occurs with ad-hoc signed apps on other machines
- For distribution, use proper code signing and notarization

**Error: "DiskHog can't be opened because Apple cannot check it"**
- Right-click the app and select "Open"
- Click "Open" in the confirmation dialog
- For distribution, notarize the application

## Clean Build

To start fresh:

```bash
# Remove build artifacts
rm -rf build

# Remove DMG
rm -f DiskHog-*.dmg

# Clean Xcode build
xcodebuild clean -project DiskHog.xcodeproj -scheme DiskHog -configuration Release
```

## Documentation

- **BUILD_CONFIGURATION.md**: Detailed build configuration reference
- **TESTING_GUIDE.md**: Comprehensive testing procedures
- **BUILD_README.md**: This file

## Distribution Checklist

Before distributing DiskHog:

- [ ] All unit tests pass
- [ ] All UI tests pass
- [ ] Release build completes without warnings
- [ ] Application is properly code signed
- [ ] Application is notarized (for distribution)
- [ ] DMG is created successfully
- [ ] Full testing completed on clean system
- [ ] Version number updated in Info.plist
- [ ] Release notes prepared
- [ ] Documentation updated

## Support

For build issues:
1. Check the troubleshooting section above
2. Review Xcode build logs
3. Verify all prerequisites are met
4. Ensure you're using compatible macOS and Xcode versions

## Version History

- **1.0**: Initial release build configuration
