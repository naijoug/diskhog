//
//  PermissionManagerTests.swift
//  DiskHogTests
//
//  Created on 2026-04-20.
//

import XCTest
@testable import DiskHog

final class PermissionManagerTests: XCTestCase {

    var testHomeDirectory: URL!
    var userDefaults: UserDefaults!
    var sut: PermissionManager!
    var suiteName: String!

    override func setUpWithError() throws {
        try super.setUpWithError()
        testHomeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DiskHogPermissionTests_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: testHomeDirectory, withIntermediateDirectories: true)

        suiteName = "DiskHogPermissionTests.\(UUID().uuidString)"
        userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)

        sut = PermissionManager(
            fileManager: .default,
            userDefaults: userDefaults,
            homeDirectoryProvider: { [testHomeDirectory] in
                testHomeDirectory!
            }
        )
    }

    override func tearDownWithError() throws {
        if let testHomeDirectory, FileManager.default.fileExists(atPath: testHomeDirectory.path) {
            try? FileManager.default.removeItem(at: testHomeDirectory)
        }
        if let suiteName {
            userDefaults?.removePersistentDomain(forName: suiteName)
        }
        sut = nil
        userDefaults = nil
        testHomeDirectory = nil
        suiteName = nil
        try super.tearDownWithError()
    }

    func testHasFullDiskAccess_WhenTCCDatabaseReadable_ReturnsTrue() throws {
        let tccDirectory = testHomeDirectory
            .appendingPathComponent("Library/Application Support/com.apple.TCC", isDirectory: true)
        try FileManager.default.createDirectory(at: tccDirectory, withIntermediateDirectories: true)
        let tccDatabase = tccDirectory.appendingPathComponent("TCC.db")
        try Data("test".utf8).write(to: tccDatabase)

        XCTAssertTrue(sut.hasFullDiskAccess())
    }

    func testHasFullDiskAccess_WhenProtectedDirectoryReadable_ReturnsTrue() throws {
        let safariDirectory = testHomeDirectory
            .appendingPathComponent("Library/Safari", isDirectory: true)
        try FileManager.default.createDirectory(at: safariDirectory, withIntermediateDirectories: true)
        try Data("history".utf8).write(to: safariDirectory.appendingPathComponent("History.db"))

        XCTAssertTrue(sut.hasFullDiskAccess())
    }

    func testHasFullDiskAccess_WhenProtectedDirectoryReadableButEmpty_ReturnsTrue() throws {
        let safariDirectory = testHomeDirectory
            .appendingPathComponent("Library/Safari", isDirectory: true)
        try FileManager.default.createDirectory(at: safariDirectory, withIntermediateDirectories: true)

        XCTAssertTrue(sut.hasFullDiskAccess())
    }

    func testHasFullDiskAccess_WhenProtectedDirectoriesMissing_ReturnsFalse() {
        XCTAssertFalse(sut.hasFullDiskAccess())
    }

    func testIsFirstLaunch_DefaultsToTrue() {
        XCTAssertTrue(sut.isFirstLaunch())
    }

    func testMarkFirstLaunchCompleted_UpdatesFirstLaunchState() {
        sut.markFirstLaunchCompleted()

        XCTAssertFalse(sut.isFirstLaunch())
    }
}
