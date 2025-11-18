# DiskHog Testing Guide

## Testing the Release Build on a Clean macOS System

This guide provides instructions for testing the DiskHog application on a clean macOS system to ensure it works correctly for end users.

## Prerequisites

- macOS 13.0 (Ventura) or later
- Administrator access to the test system
- The DiskHog DMG file

## Installation Testing

### 1. Mount the DMG

1. Double-click `DiskHog-1.0.dmg`
2. A Finder window should open showing:
   - DiskHog.app
   - Applications folder shortcut

**Expected Result:** DMG mounts without errors

### 2. Install the Application

1. Drag `DiskHog.app` to the Applications folder
2. Wait for the copy to complete
3. Eject the DMG

**Expected Result:** Application copies successfully to /Applications

### 3. First Launch

1. Open Applications folder
2. Double-click DiskHog.app
3. If Gatekeeper warning appears:
   - Click "Cancel"
   - Right-click DiskHog.app
   - Select "Open"
   - Click "Open" in the confirmation dialog

**Expected Result:** Application launches and menu bar icon appears

## Functional Testing

### Test 1: Menu Bar Icon

**Steps:**
1. Look for the DiskHog icon in the menu bar (top-right of screen)
2. The icon should be visible and use the "externaldrive.fill" symbol

**Expected Result:** ✅ Menu bar icon is visible and properly rendered

### Test 2: Welcome Screen (First Launch)

**Steps:**
1. On first launch, a welcome screen should appear
2. The screen should explain the need for Full Disk Access permission

**Expected Result:** ✅ Welcome screen displays with clear instructions

### Test 3: Permission Request

**Steps:**
1. Click the button to open System Settings
2. Navigate to Privacy & Security > Full Disk Access
3. Enable DiskHog in the list
4. Restart DiskHog if prompted

**Expected Result:** ✅ System Settings opens to correct location

### Test 4: Disk Scanning

**Steps:**
1. Click the menu bar icon
2. The main window should open
3. Disk scanning should start automatically
4. Progress indicator should be visible

**Expected Result:** 
- ✅ Window opens successfully
- ✅ Scanning starts automatically
- ✅ Progress is displayed

### Test 5: Disk Usage List

**Steps:**
1. Wait for initial scan to complete
2. Verify the list shows directories with:
   - Directory/file names
   - File paths
   - Size information
   - Percentage of total space
3. Items should be sorted by size (largest first)

**Expected Result:** 
- ✅ List displays correctly
- ✅ All information is accurate
- ✅ Sorting is correct

### Test 6: Directory Navigation

**Steps:**
1. Click on a directory in the list
2. The view should navigate into that directory
3. Click the back button
4. The view should return to the previous level

**Expected Result:** 
- ✅ Navigation works smoothly
- ✅ Back button functions correctly
- ✅ No crashes or errors

### Test 7: Refresh Functionality

**Steps:**
1. Click the refresh button
2. Scanning should restart
3. Data should update

**Expected Result:** 
- ✅ Refresh triggers new scan
- ✅ Data updates correctly

### Test 8: Statistics View

**Steps:**
1. Switch to the Statistics tab
2. Verify chart displays (may be empty on first day)
3. Try switching between line chart and pie chart views

**Expected Result:** 
- ✅ Statistics view loads
- ✅ Chart type switcher works
- ✅ No errors displayed

### Test 9: Snapshot Creation

**Steps:**
1. Wait for the application to create a daily snapshot
2. Check that snapshot data is saved to:
   `~/Library/Application Support/DiskHog/`

**Expected Result:** 
- ✅ Snapshot files are created
- ✅ Files are in JSON format
- ✅ Data is valid

### Test 10: Error Handling

**Steps:**
1. Try to scan a directory without proper permissions
2. Verify error message is displayed
3. Error should be user-friendly and in Chinese

**Expected Result:** 
- ✅ Errors are caught gracefully
- ✅ Error messages are clear
- ✅ Application doesn't crash

### Test 11: Performance

**Steps:**
1. Scan a large directory (e.g., home folder)
2. Monitor CPU and memory usage
3. Verify UI remains responsive

**Expected Result:** 
- ✅ Scanning completes in reasonable time
- ✅ CPU usage is acceptable
- ✅ Memory usage is reasonable
- ✅ UI doesn't freeze

### Test 12: Application Quit

**Steps:**
1. Quit the application using Cmd+Q or menu
2. Verify it quits cleanly
3. Relaunch the application
4. Verify previous data is preserved

**Expected Result:** 
- ✅ Application quits without errors
- ✅ Relaunches successfully
- ✅ Data persists between sessions

## Accessibility Testing

### Test 13: VoiceOver Support

**Steps:**
1. Enable VoiceOver (Cmd+F5)
2. Navigate through the application
3. Verify all elements are properly labeled

**Expected Result:** 
- ✅ All UI elements are accessible
- ✅ Labels are descriptive
- ✅ Navigation is logical

### Test 14: Keyboard Navigation

**Steps:**
1. Use Tab key to navigate
2. Use arrow keys in lists
3. Use Enter/Space to activate buttons

**Expected Result:** 
- ✅ All controls are keyboard accessible
- ✅ Focus indicators are visible
- ✅ Keyboard shortcuts work

### Test 15: Dynamic Type

**Steps:**
1. Open System Settings > Accessibility > Display
2. Increase text size
3. Verify DiskHog text scales appropriately

**Expected Result:** 
- ✅ Text scales with system settings
- ✅ Layout adapts correctly
- ✅ No text is cut off

## Dark Mode Testing

### Test 16: Dark Mode Appearance

**Steps:**
1. Switch to Dark Mode (System Settings > Appearance)
2. Verify DiskHog adapts correctly
3. Check that all text is readable
4. Verify icons are appropriate for dark background

**Expected Result:** 
- ✅ Dark mode is fully supported
- ✅ All colors are appropriate
- ✅ Contrast is sufficient

## Stress Testing

### Test 17: Large Directory Scan

**Steps:**
1. Scan a directory with thousands of files
2. Monitor performance
3. Verify no crashes or hangs

**Expected Result:** 
- ✅ Handles large directories
- ✅ Performance is acceptable
- ✅ No memory leaks

### Test 18: Long-Running Operation

**Steps:**
1. Leave application running for extended period
2. Verify daily snapshots are created
3. Check for memory leaks

**Expected Result:** 
- ✅ Application remains stable
- ✅ Snapshots created on schedule
- ✅ No memory growth over time

## Uninstallation Testing

### Test 19: Clean Uninstall

**Steps:**
1. Quit DiskHog
2. Delete DiskHog.app from Applications
3. Delete application data:
   - `~/Library/Application Support/DiskHog/`
   - `~/Library/Preferences/com.diskhog.DiskHog.plist`
4. Verify all files are removed

**Expected Result:** 
- ✅ Application uninstalls cleanly
- ✅ No orphaned files remain

## Test Results Template

Use this template to record test results:

```
Test Date: _______________
macOS Version: _______________
DiskHog Version: 1.0
Tester: _______________

| Test # | Test Name | Pass/Fail | Notes |
|--------|-----------|-----------|-------|
| 1 | Menu Bar Icon | ☐ Pass ☐ Fail | |
| 2 | Welcome Screen | ☐ Pass ☐ Fail | |
| 3 | Permission Request | ☐ Pass ☐ Fail | |
| 4 | Disk Scanning | ☐ Pass ☐ Fail | |
| 5 | Disk Usage List | ☐ Pass ☐ Fail | |
| 6 | Directory Navigation | ☐ Pass ☐ Fail | |
| 7 | Refresh Functionality | ☐ Pass ☐ Fail | |
| 8 | Statistics View | ☐ Pass ☐ Fail | |
| 9 | Snapshot Creation | ☐ Pass ☐ Fail | |
| 10 | Error Handling | ☐ Pass ☐ Fail | |
| 11 | Performance | ☐ Pass ☐ Fail | |
| 12 | Application Quit | ☐ Pass ☐ Fail | |
| 13 | VoiceOver Support | ☐ Pass ☐ Fail | |
| 14 | Keyboard Navigation | ☐ Pass ☐ Fail | |
| 15 | Dynamic Type | ☐ Pass ☐ Fail | |
| 16 | Dark Mode | ☐ Pass ☐ Fail | |
| 17 | Large Directory | ☐ Pass ☐ Fail | |
| 18 | Long-Running | ☐ Pass ☐ Fail | |
| 19 | Clean Uninstall | ☐ Pass ☐ Fail | |

Overall Result: ☐ Pass ☐ Fail

Issues Found:
1. _______________________________________________
2. _______________________________________________
3. _______________________________________________
```

## Reporting Issues

If any tests fail, document:
1. Test number and name
2. Steps to reproduce
3. Expected vs actual behavior
4. Screenshots or screen recordings
5. System information (macOS version, hardware)
6. Console logs (if applicable)

## Success Criteria

The build is ready for distribution when:
- ✅ All functional tests pass
- ✅ All accessibility tests pass
- ✅ Performance is acceptable
- ✅ No critical bugs found
- ✅ Application installs and uninstalls cleanly
