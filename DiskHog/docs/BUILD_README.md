# DiskHog Build and Packaging

Use this guide for local packaging and troubleshooting. Run commands from the repository root. Signing and notarization are documented in the canonical [Release Process](./BUILD_CONFIGURATION.md#release-process).

## Quick Start

To build and package DiskHog in one command:

```bash
./DiskHog/scripts/build-and-package.sh --yes
```

This will:
1. Verify the build configuration
2. Build the Release version
3. Run the app startup smoke test
4. Create a DMG installer

## Signed Candidates With Updates

```bash
./DiskHog/scripts/release.sh
./DiskHog/scripts/release.sh --draft
```

These commands load your Apple signing identity and notarization Keychain profile from external private config (`$APPLE_RELEASE_CONFIG`, `~/.config/naijoug/apple-release.env`, or process environment). They notarize/staple both the app and DMG and create a signed Sparkle update feed and ZIP under `DiskHog/dist/`; `--draft` uploads to the verified personal GitHub repository. No secrets are stored in source. See [Automatic Updates](./AUTO_UPDATES.md) for setup, versioning, and release acceptance.

## Individual Scripts

### verify-build-config.sh
Verifies the effective Xcode Release build settings and fails when required distribution settings are missing.

```bash
./DiskHog/scripts/verify-build-config.sh
```

### build-release.sh
Builds the application in Release configuration with optimizations enabled and code coverage instrumentation disabled.

```bash
./DiskHog/scripts/build-release.sh
```

Output: `./DiskHog/build/Build/Products/Release/DiskHog.app`

### smoke-launch.sh
Launches the built app outside XCTest and fails if it exits during startup.

```bash
./DiskHog/scripts/smoke-launch.sh
```

### create-dmg.sh
Creates a DMG installer from the built application.

```bash
./DiskHog/scripts/create-dmg.sh
```

Output: `./DiskHog/DiskHog-<version>.dmg`

Packaging uses a unique temporary mount point and configures that exact folder, so an already-mounted DiskHog image or a path containing spaces does not redirect packaging to another volume. The exit trap attempts to unmount its own temporary image on failure.

## Build Configuration

Use [Build Configuration](./BUILD_CONFIGURATION.md) for compiler settings, Hardened Runtime, Developer ID signing, and notarization credentials. The app entitlement file is [DiskHog.entitlements](../DiskHog/DiskHog.entitlements).

Without `DEVELOPER_ID_APPLICATION`, the scripts build with ad-hoc signing for local validation. For a public distribution build, follow the [Release Process](./BUILD_CONFIGURATION.md#release-process), then record the actual results in the [Distribution Checklist](./DISTRIBUTION_CHECKLIST.md).

`--yes` skips the packaging script's interactive continuation prompt. `--notarize` additionally submits the artifact to Apple and requires signing credentials; use it when the task includes notarization.

## Testing

- For code changes, select checks using [Development Verification](./TESTING_GUIDE.md#development-verification).
- After `build-release.sh`, run `./DiskHog/scripts/smoke-launch.sh`; the all-in-one packaging command already includes this check.
- UI/smoke mode uses in-memory storage and disables the scheduler. It does not validate production storage or Full Disk Access. See [Test Isolation](./TESTING_GUIDE.md#test-isolation).
- Before distribution, follow [Manual Release Testing](./TESTING_GUIDE.md#testing-the-release-build-on-a-clean-macos-system) on a clean macOS account and record build, machine, date, and results.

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
└── DiskHog-<version>.dmg                      # DMG installer
```

## Troubleshooting

### Build Fails

**Error: "xcodebuild: command not found"**
- Install Xcode Command Line Tools: `xcode-select --install`

**Error: "Code signing failed"**
- For local testing, ensure `CODE_SIGN_IDENTITY="-"` is set
- For distribution, verify your certificate is installed

**Error: "No such file or directory"**
- Ensure you're running commands from the repository root unless a script says otherwise
- Check that all source files are present

### DMG Creation Fails

**Error: "Application not found"**
- Run `build-release.sh` first
- Verify the app exists at `./DiskHog/build/Build/Products/Release/DiskHog.app`

**Error: "hdiutil: create failed"**
- Check available disk space
- Ensure you have write permissions
- Try removing old build artifacts: `rm -rf DiskHog/build` (generated build output only)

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
rm -rf DiskHog/build

# Remove DMG
rm -f DiskHog/DiskHog-*.dmg

# Clean Xcode build
xcodebuild clean -project DiskHog/DiskHog.xcodeproj -scheme DiskHog -configuration Release
```

## Documentation

- [Build Configuration](./BUILD_CONFIGURATION.md): canonical build settings and release process.
- [Testing Guide](./TESTING_GUIDE.md): scoped development checks and manual release procedures.
- [Distribution Checklist](./DISTRIBUTION_CHECKLIST.md): signing, notarization, clean-account checks, and release evidence.

## Support

For build issues:
1. Check the troubleshooting section above
2. Review Xcode build logs
3. Verify all prerequisites are met
4. Ensure you're using compatible macOS and Xcode versions

## Version History

- **1.0**: Initial release build configuration
