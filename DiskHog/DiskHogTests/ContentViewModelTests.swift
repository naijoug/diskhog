//
//  ContentViewModelTests.swift
//  DiskHogTests
//
//  Created on 2026-04-20.
//

import XCTest
@testable import DiskHog

@MainActor
final class ContentViewModelTests: XCTestCase {
    final class MockPermissionManager: PermissionManaging {
        var hasFullDiskAccessValue = false
        var firstLaunchValue = true
        var markFirstLaunchCompletedCalled = false
        
        func hasFullDiskAccess() -> Bool {
            hasFullDiskAccessValue
        }
        
        func isFirstLaunch() -> Bool {
            firstLaunchValue
        }
        
        func markFirstLaunchCompleted() {
            markFirstLaunchCompletedCalled = true
        }
    }
    
    var permissionManager: MockPermissionManager!
    var sut: ContentViewModel!
    
    override func setUp() {
        super.setUp()
        permissionManager = MockPermissionManager()
        sut = ContentViewModel(
            permissionManager: permissionManager,
            startInStatistics: false,
            isUITesting: false
        )
    }
    
    override func tearDown() {
        sut = nil
        permissionManager = nil
        super.tearDown()
    }
    
    func testInit_WithStartInStatistics_SelectsStatisticsTab() {
        sut = ContentViewModel(
            permissionManager: permissionManager,
            startInStatistics: true,
            isUITesting: false
        )
        
        XCTAssertEqual(sut.selectedTab, .statistics)
    }

    func testInitialState_KeepsPermissionGateClosedUntilAccessIsChecked() {
        XCTAssertTrue(sut.showWelcome && !sut.hasPermission)

        permissionManager.hasFullDiskAccessValue = true
        sut.refreshPermissionStatus()

        XCTAssertFalse(sut.showWelcome && !sut.hasPermission)
        XCTAssertTrue(sut.hasPermission)
    }
    
    func testRefreshPermissionStatus_InUITesting_DisablesWelcomeAndGrantsPermission() {
        sut = ContentViewModel(
            permissionManager: permissionManager,
            startInStatistics: false,
            isUITesting: true
        )
        
        sut.refreshPermissionStatus()
        
        XCTAssertTrue(sut.hasPermission)
        XCTAssertFalse(sut.showWelcome)
    }
    
    func testRefreshPermissionStatus_OnFirstLaunch_ShowsWelcome() {
        permissionManager.firstLaunchValue = true
        permissionManager.hasFullDiskAccessValue = false
        
        sut.refreshPermissionStatus()
        
        XCTAssertFalse(sut.hasPermission)
        XCTAssertTrue(sut.showWelcome)
    }
    
    func testRefreshPermissionStatus_AfterFirstLaunchWithoutPermission_ShowsWelcome() {
        permissionManager.firstLaunchValue = false
        permissionManager.hasFullDiskAccessValue = false
        
        sut.refreshPermissionStatus()
        
        XCTAssertFalse(sut.hasPermission)
        XCTAssertTrue(sut.showWelcome)
    }
    
    func testRefreshPermissionStatus_AfterFirstLaunchWithPermission_HidesWelcome() {
        permissionManager.firstLaunchValue = false
        permissionManager.hasFullDiskAccessValue = true
        
        sut.refreshPermissionStatus()
        
        XCTAssertTrue(sut.hasPermission)
        XCTAssertFalse(sut.showWelcome)
    }
    
    func testHandlePermissionChange_WhenGranted_HidesWelcome() {
        sut.showWelcome = true
        
        sut.handlePermissionChange(true)
        
        XCTAssertFalse(sut.showWelcome)
    }
    
    func testSelectTab_UpdatesSelectedTab() {
        sut.selectTab(.statistics)
        XCTAssertEqual(sut.selectedTab, .statistics)
        
        sut.selectTab(.diskUsage)
        XCTAssertEqual(sut.selectedTab, .diskUsage)
    }

    func testAppBootstrap_WhenDependencyCreationFails_StoresStartupError() {
        struct BootstrapTestError: LocalizedError {
            var errorDescription: String? { "测试启动失败" }
        }

        let bootstrap = AppBootstrap(
            dependenciesProvider: { throw BootstrapTestError() },
            shouldStartScheduler: false,
            isUITesting: false
        )

        XCTAssertNil(bootstrap.dependencies)
        XCTAssertEqual(bootstrap.startupErrorMessage, "测试启动失败")
    }

    func testAppBootstrap_WhenDependencyCreationSucceeds_StoresDependencies() {
        let dependencies = AppDependencies.makePreview()

        let bootstrap = AppBootstrap(
            dependenciesProvider: { dependencies },
            shouldStartScheduler: false,
            isUITesting: false
        )

        XCTAssertNotNil(bootstrap.dependencies)
        XCTAssertNil(bootstrap.startupErrorMessage)
    }

    func testAppBootstrap_UnitTestHostUsesIsolatedStorageWithoutScheduler() {
        XCTAssertTrue(AppEnvironment.isUnitTesting)
        let bootstrap = AppBootstrap(isUITesting: false)
        XCTAssertTrue(bootstrap.dependencies?.storageService is InMemoryStorageService)
        XCTAssertNil(bootstrap.snapshotScheduler)
        XCTAssertNil(bootstrap.startupErrorMessage)
    }

    func testAppBootstrap_UITestingUsesIsolatedStorageWithoutScheduler() {
        let bootstrap = AppBootstrap(isUITesting: true, isUnitTesting: false)
        XCTAssertTrue(bootstrap.dependencies?.storageService is InMemoryStorageService)
        XCTAssertNil(bootstrap.snapshotScheduler)
        XCTAssertNil(bootstrap.startupErrorMessage)
    }
}
