# DiskHog Distribution Checklist

Use this checklist before distributing DiskHog to ensure quality and compliance.

## Pre-Build Checklist

### Code Quality
- [ ] All source files compile without errors
- [ ] All source files compile without warnings
- [ ] Code follows Swift style guidelines
- [ ] No debug code or print statements in production code
- [ ] All TODOs and FIXMEs are resolved or documented

### Testing
- [ ] All unit tests pass
- [ ] All integration tests pass
- [ ] All UI tests pass
- [ ] Manual testing completed
- [ ] No known critical bugs
- [ ] No known security vulnerabilities

### Version Information
- [ ] App target `MARKETING_VERSION` updated for Debug and Release and verified in the built Info.plist (`CFBundleShortVersionString`)
- [ ] App target `CURRENT_PROJECT_VERSION` increased for both configurations and verified in the built Info.plist (`CFBundleVersion`)
- [ ] Version number updated in DMG filename
- [ ] Release notes prepared
- [ ] CHANGELOG updated

### Documentation
- [ ] README.md is up to date
- [ ] User documentation is complete
- [ ] Build documentation is accurate
- [ ] API documentation is current (if applicable)
- [ ] Known issues are documented

## Build Checklist

### Configuration
- [ ] Build configuration verified (`./DiskHog/scripts/verify-build-config.sh`)
- [ ] Release configuration selected
- [ ] Compiler optimizations enabled
- [ ] Code coverage instrumentation disabled for Release (`ENABLE_CODE_COVERAGE = NO`, `CLANG_COVERAGE_MAPPING = NO`)
- [ ] Debug assertions disabled
- [ ] Hardened Runtime enabled
- [ ] Release entitlements do not include `com.apple.security.get-task-allow=true`

### Code Signing
- [ ] Code signing certificate installed
- [ ] Correct signing identity configured
- [ ] Entitlements file is correct
- [ ] Provisioning profile valid (if applicable)

### Build Process
- [ ] Clean build performed with `./DiskHog/scripts/build-release.sh`
- [ ] Release build completes successfully
- [ ] No build warnings
- [ ] Build artifacts generated correctly
- [ ] Application bundle is valid
  - [ ] `codesign --verify --deep --strict --verbose=2 ./DiskHog/build/Build/Products/Release/DiskHog.app`

### Application Validation
- [ ] Startup smoke test passes: `./DiskHog/scripts/smoke-launch.sh`
- [ ] Application launches successfully from `/Applications`
- [ ] Menu bar icon appears
- [ ] All features work as expected
- [ ] No crashes during basic usage
- [ ] Memory usage is reasonable
- [ ] CPU usage is reasonable

## Packaging Checklist

### DMG Creation
- [ ] DMG created successfully with `./DiskHog/scripts/create-dmg.sh`
- [ ] DMG mounts without errors
- [ ] DMG contains correct files
- [ ] DMG appearance is correct
- [ ] Applications symlink works
- [ ] DMG size is reasonable

### DMG Contents
- [ ] DiskHog.app is present
- [ ] Application icon is correct
- [ ] Applications folder shortcut is present
- [ ] No unnecessary files included
- [ ] File permissions are correct

## Testing Checklist

### Installation Testing
- [ ] DMG mounts on clean system
- [ ] Application installs correctly
- [ ] Application launches after installation
- [ ] First-run experience works
- [ ] Permissions are requested correctly

### Functional Testing
- [ ] Menu bar icon appears
- [ ] Main window opens
- [ ] Disk scanning works
- [ ] Directory navigation works
- [ ] Statistics view works
- [ ] Charts display correctly
- [ ] Refresh functionality works
- [ ] Error handling works
- [ ] Data persistence works

### Compatibility Testing
- [ ] Works on macOS 13.0 (Ventura)
- [ ] Works on macOS 14.0 (Sonoma)
- [ ] Works on macOS 15.0 (Sequoia) if available
- [ ] Works on Intel Macs
- [ ] Works on Apple Silicon Macs

### Accessibility Testing
- [ ] VoiceOver support works
- [ ] Keyboard navigation works
- [ ] Dynamic Type support works
- [ ] High contrast mode works
- [ ] Reduced motion support works

### Appearance Testing
- [ ] Light mode appearance is correct
- [ ] Dark mode appearance is correct
- [ ] All icons are appropriate
- [ ] All text is readable
- [ ] Layout is correct at different window sizes

### Performance Testing
- [ ] Scanning performance is acceptable
- [ ] UI remains responsive during scanning
- [ ] Memory usage is stable
- [ ] No memory leaks detected
- [ ] Application quits cleanly

## Security Checklist

### Code Signing
- [ ] `DEVELOPER_ID_APPLICATION` points to a valid Developer ID Application certificate
- [ ] Application is properly signed
- [ ] Signature is valid: `codesign --verify --deep --strict --verbose=2 ./DiskHog/build/Build/Products/Release/DiskHog.app`
- [ ] Hardened Runtime is enabled: `codesign -dvv --verbose=4 ./DiskHog/build/Build/Products/Release/DiskHog.app`
- [ ] Entitlements are correct
- [ ] No unsigned code or libraries

### Notarization (for distribution)
- [ ] Notary credentials are stored with `xcrun notarytool store-credentials "DiskHogNotary" ...`
- [ ] Notary profile works: `xcrun notarytool history --keychain-profile DiskHogNotary`
- [ ] `./DiskHog/scripts/build-and-package.sh --notarize --yes` fails before building when the notary profile is unavailable
- [ ] Distribution package created with `./DiskHog/scripts/build-and-package.sh --notarize --yes`
- [ ] Notarization completed successfully
- [ ] For unsuccessful submissions, inspect the reported evidence folder and any downloaded `notary.log.json`
- [ ] Read the built version with `version=$(plutil -extract CFBundleShortVersionString raw DiskHog/build/Build/Products/Release/DiskHog.app/Contents/Info.plist)`
- [ ] Verify the stapled ticket with `xcrun stapler validate "./DiskHog/DiskHog-$version.dmg"`
- [ ] Check Gatekeeper with `spctl -a -vv -t open --context context:primary-signature "./DiskHog/DiskHog-$version.dmg"`

### Clean-Account Verification
- [ ] Fresh macOS user has no prior `~/Library/Application Support/DiskHog/` state
- [ ] Stapled DMG opens offline without unidentified-developer warnings
- [ ] DiskHog installs into `/Applications`
- [ ] Full Disk Access can be granted from the onboarding flow
- [ ] App detects the permission change without a full reinstall
- [ ] Disk scan populates real home-directory data
- [ ] Snapshot JSON appears under `~/Library/Application Support/DiskHog/`
- [ ] Verification date, macOS version, machine type, and rough edges are recorded in Notes

### Privacy
- [ ] Privacy policy is included (if applicable)
- [ ] Data collection is documented
- [ ] User consent is obtained where required
- [ ] No unauthorized data transmission
- [ ] Local data is properly secured

### Permissions
- [ ] Only necessary permissions requested
- [ ] Permission requests are explained
- [ ] Permission denials are handled gracefully
- [ ] No unauthorized file access

## Automatic Update Acceptance

- [ ] The release build number is higher than all published stable builds
- [ ] The application and DMG are both notarized and stapled
- [ ] Sparkle verifies the signed appcast and ZIP; tampered inputs are rejected
- [ ] The public feed references the correct fixed-version download and size
- [ ] Update from the prior installed version completes and relaunches
- [ ] Existing history remains readable after upgrading
- [ ] Offline, insufficient-space and read-only-installation failures are recoverable
- [ ] The automatic-check preference persists and manual checking works
- [ ] Latest assets and SHA256SUMS match the tested candidate

See [Automatic Updates](./AUTO_UPDATES.md) for the signed candidate and draft workflow.

## Distribution Checklist

### Files to Distribute
- [ ] `DiskHog-<version>.dmg`
- [ ] README.md or user guide
- [ ] LICENSE file
- [ ] Release notes

### Distribution Channels
- [ ] GitHub release created (if applicable)
- [ ] Download link is accessible
- [ ] Website updated (if applicable)
- [ ] Social media announcement prepared (if applicable)

### Support
- [ ] Support email or contact method available
- [ ] Bug reporting process documented
- [ ] FAQ prepared
- [ ] Known issues documented

## Post-Distribution Checklist

### Monitoring
- [ ] Monitor for crash reports
- [ ] Monitor for user feedback
- [ ] Monitor for security issues
- [ ] Track download statistics (if applicable)

### Follow-up
- [ ] Respond to user feedback
- [ ] Address critical bugs promptly
- [ ] Plan for next release
- [ ] Update documentation based on feedback

## Sign-off

### Developer Sign-off
- [ ] I have completed all items in this checklist
- [ ] I have tested the application thoroughly
- [ ] I believe this build is ready for distribution

**Developer Name:** _______________
**Date:** _______________
**Signature:** _______________

### QA Sign-off (if applicable)
- [ ] All tests have passed
- [ ] No critical issues found
- [ ] Build is approved for distribution

**QA Name:** _______________
**Date:** _______________
**Signature:** _______________

## Notes

Use this section to document any exceptions, known issues, or special considerations:

_______________________________________________
_______________________________________________
_______________________________________________
_______________________________________________

## Version History

| Version | Date | Distributed By | Notes |
|---------|------|----------------|-------|
| 1.0 | | | Initial release |
| | | | |
| | | | |

## References

- [Build Configuration](./BUILD_CONFIGURATION.md#release-process) - Build settings, signing, and notarization process
- [Testing Guide](./TESTING_GUIDE.md) - Scoped development checks and manual release procedures
- [Build and Packaging](./BUILD_README.md) - Local packaging and troubleshooting
