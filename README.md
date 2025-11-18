# DiskHog

**Find what's hogging your disk**

DiskHog is a native macOS application built with Swift and SwiftUI that helps you identify and monitor disk space usage on your Mac.

## Features

- 🔍 Detailed disk usage analysis
- 📊 Daily disk usage statistics with charts
- 🎯 Menu bar app for quick access
- 🚀 Native macOS performance
- 🎨 SwiftUI interface

## Requirements

- macOS 13.0 (Ventura) or later
- Xcode 15.0 or later (for development)

## Project Structure

```
DiskHog/
├── DiskHog/
│   ├── Models/          # Data models
│   ├── Services/        # Business logic services
│   ├── ViewModels/      # MVVM ViewModels
│   ├── Views/           # SwiftUI views
│   ├── Assets.xcassets/ # App icons and assets
│   ├── DiskHogApp.swift # App entry point
│   └── Info.plist       # App configuration
└── DiskHog.xcodeproj/   # Xcode project
```

## Building

### Development Build

1. Open `DiskHog.xcodeproj` in Xcode
2. Select the DiskHog scheme
3. Build and run (⌘R)

### Release Build

For creating a distributable version:

```bash
# Quick build and package
./build-and-package.sh

# Or step by step:
./verify-build-config.sh  # Verify configuration
./build-release.sh        # Build release version
./create-dmg.sh          # Create DMG installer
```

See [BUILD_README.md](BUILD_README.md) for detailed build instructions.

## Architecture

DiskHog follows the MVVM (Model-View-ViewModel) architecture pattern:

- **Models**: Data structures for disk items, snapshots, and chart data
- **Services**: Disk scanning, storage, and chart data processing
- **ViewModels**: Business logic and state management
- **Views**: SwiftUI user interface components

## Development Status

This project is currently under active development. See `.kiro/specs/diskhog/tasks.md` for the implementation roadmap.

## License

Copyright © 2025. All rights reserved.
