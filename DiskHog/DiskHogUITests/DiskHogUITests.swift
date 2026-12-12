//
//  DiskHogUITests.swift
//  DiskHogUITests
//
//  Created on 2025-11-18.
//

import XCTest
import AppKit

/// UI 测试套件，测试 DiskHog 应用的用户界面交互
final class DiskHogUITests: XCTestCase {
    
    var app: XCUIApplication!
    
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIApplication().terminate()
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
    }
    
    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }
    
    private func waitForMainWindow(timeout: TimeInterval = 5) {
        app.activate()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: timeout), "主窗口应该存在")
    }
    
    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    private var refreshButton: XCUIElement {
        let identifiedButton = app.buttons["refreshButton"]
        return identifiedButton.exists ? identifiedButton : app.buttons["刷新"]
    }

    private var backButton: XCUIElement {
        let identifiedButton = app.buttons["backButton"]
        return identifiedButton.exists ? identifiedButton : app.buttons["返回上级目录"]
    }

    private func relaunch(with arguments: [String]) {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }
    
    // MARK: - 测试菜单栏和窗口显示
    
    /// 测试应用启动和主窗口显示
    func testApplicationLaunchAndWindowDisplay() throws {
        // 验证应用已启动
        XCTAssertTrue(app.exists, "应用应该成功启动")
        
        // 验证主窗口存在
        waitForMainWindow()
        
        // 验证应用头部显示
        let appHeader = element("appHeader")
        XCTAssertTrue(appHeader.waitForExistence(timeout: 5), "应用头部应该显示")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(appHeader.frame), "应用头部不应被窗口裁切")
    }
    
    /// 测试 TabView 标签页存在
    func testTabViewExists() throws {
        // 等待主界面加载
        waitForMainWindow()
        // 验证磁盘占用标签页
        let diskUsageTab = element("磁盘占用")
        XCTAssertTrue(diskUsageTab.waitForExistence(timeout: 5), "磁盘占用标签页应该存在")
        
        // 验证统计标签页
        let statisticsTab = element("统计")
        XCTAssertTrue(statisticsTab.exists, "统计标签页应该存在")
    }

    func testMenuBarEntryOpensDiskUsageAndNavigates() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-menu-bar"])
        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5), app.debugDescription)
        statusItem.click()

        let documents = app.buttons["diskItem.Documents"]
        XCTAssertTrue(documents.waitForExistence(timeout: 5), app.debugDescription)
        let updateButton = app.buttons["checkForUpdatesButton"]
        XCTAssertTrue(updateButton.exists, "菜单栏应提供检查更新入口")
        XCTAssertFalse(updateButton.isEnabled, "UI 测试不应启动更新网络请求")
        let updateMenuScreenshot = XCTAttachment(screenshot: app.screenshot())
        updateMenuScreenshot.name = "Menu bar update controls"
        updateMenuScreenshot.lifetime = .keepAlways
        add(updateMenuScreenshot)
        documents.click()
        XCTAssertTrue(element("diskItem.report.pdf").waitForExistence(timeout: 5))
        backButton.click()
        XCTAssertTrue(documents.waitForExistence(timeout: 5))
    }
    
    // MARK: - 测试列表导航和返回功能
    
    /// 测试磁盘占用列表显示
    func testDiskUsageListDisplay() throws {
        waitForMainWindow()
        
        // 验证刷新按钮存在
        let refreshButton = refreshButton
        XCTAssertTrue(refreshButton.waitForExistence(timeout: 5), "刷新按钮应该存在")

        XCTAssertTrue(element("diskItemsList").waitForExistence(timeout: 5), "磁盘项目列表应该显示")
        XCTAssertTrue(app.buttons["diskItem.Documents"].waitForExistence(timeout: 5), "应该显示 Documents 文件夹")
        XCTAssertTrue(app.buttons["diskItem.Downloads"].waitForExistence(timeout: 5), "应该显示 Downloads 文件夹")
    }
    
    /// 测试目录导航功能
    func testDirectoryNavigation() throws {
        waitForMainWindow()
        
        let documentsFolder = app.buttons["diskItem.Documents"]
        XCTAssertTrue(documentsFolder.waitForExistence(timeout: 5), "应该显示 Documents 文件夹")
        documentsFolder.tap()
        
        XCTAssertTrue(element("diskItem.report.pdf").waitForExistence(timeout: 5), "应该显示 Documents 中的文件")

        let backButton = backButton
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "导航后应该显示返回按钮")
    }
    
    /// 测试返回导航功能
    func testNavigateBack() throws {
        waitForMainWindow()
        
        let documentsFolder = app.buttons["diskItem.Documents"]
        XCTAssertTrue(documentsFolder.waitForExistence(timeout: 5), "应该显示 Documents 文件夹")
        documentsFolder.tap()
        
        let backButton = backButton
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "导航后应该显示返回按钮")
        backButton.tap()
        
        let diskUsageTitle = element("diskUsageTitle")
        XCTAssertTrue(diskUsageTitle.waitForExistence(timeout: 5), "应该返回到磁盘占用根视图")
        XCTAssertTrue(app.buttons["diskItem.Documents"].waitForExistence(timeout: 5), "返回后应该重新显示根目录项目")
    }
    
    // MARK: - 测试刷新功能
    
    /// 测试刷新按钮功能
    func testRefreshButton() throws {
        waitForMainWindow()
        
        // 查找刷新按钮
        let refreshButton = refreshButton
        XCTAssertTrue(refreshButton.waitForExistence(timeout: 5), "刷新按钮应该存在")
        
        // 点击刷新按钮
        refreshButton.tap()
        
        // 验证列表仍然存在（刷新成功）
        XCTAssertTrue(app.buttons["diskItem.Documents"].waitForExistence(timeout: 5), "刷新后应该保留样例磁盘数据")
    }
    
    // MARK: - 测试图表类型切换
    
    /// 测试切换到统计标签页
    func testSwitchToStatisticsTab() throws {
        waitForMainWindow()

        app.buttons["statisticsTab"].tap()

        XCTAssertTrue(element("lineChart").waitForExistence(timeout: 5), "默认应该显示折线图")
        XCTAssertTrue(app.buttons["pieChartTypeButton"].waitForExistence(timeout: 5), "应该显示图表切换入口")
    }
    
    /// 测试图表类型切换器存在
    func testChartTypeSwitcherExists() throws {
        waitForMainWindow()

        app.buttons["statisticsTab"].tap()

        XCTAssertTrue(app.buttons["lineChartTypeButton"].waitForExistence(timeout: 5), "折线图选项应该存在")
        XCTAssertTrue(app.buttons["pieChartTypeButton"].waitForExistence(timeout: 5), "饼图选项应该存在")
    }
    
    /// 测试切换图表类型
    func testSwitchChartType() throws {
        waitForMainWindow()

        app.buttons["statisticsTab"].tap()
        XCTAssertTrue(element("lineChart").waitForExistence(timeout: 5), "默认应该显示折线图")

        app.buttons["pieChartTypeButton"].tap()

        let pieChart = element("pieChart")
        let unavailableMessage = element("pieChartUnavailableMessage")
        XCTAssertTrue(
            pieChart.waitForExistence(timeout: 5) || unavailableMessage.waitForExistence(timeout: 1),
            "切换饼图后应该显示饼图或 macOS 版本提示"
        )
        if pieChart.exists {
            XCTAssertTrue(element("category.文档").exists, "文档分类应可独立访问")
            XCTAssertTrue(element("category.下载").exists, "下载分类应可独立访问")
            let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
            screenshot.name = "Category chart"
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
    }
    
    // MARK: - 测试空状态和错误状态
    
    /// 测试空状态显示
    func testEmptyStateDisplay() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-statistics", "--ui-testing-empty-statistics"])

        waitForMainWindow()
        app.buttons["statisticsTab"].tap()

        XCTAssertTrue(element("statisticsEmptyState").waitForExistence(timeout: 5), "统计空状态应该显示")
    }
    
    // MARK: - 性能测试
    
    /// 测试应用启动性能
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            let measuredApp = XCUIApplication()
            measuredApp.launchArguments = ["--ui-testing"]
            measuredApp.launch()
        }
    }
}

/// 仅通过显式配置运行，使用真实权限和用户目录。
@MainActor
final class DiskHogReleaseAcceptanceTests: XCTestCase {
    private var candidateApp: XCUIApplication?

    override func tearDownWithError() throws {
        candidateApp?.terminate()
        candidateApp = nil
    }

    private func launchCandidate() throws -> (XCUIApplication, Date) {
        let environment = ProcessInfo.processInfo.environment
        guard let candidatePath = environment["DISKHOG_RELEASE_ACCEPTANCE_APP"] else {
            throw XCTSkip("Set DISKHOG_RELEASE_ACCEPTANCE_APP to opt into real-home acceptance testing")
        }
        continueAfterFailure = false
        let candidateURL = URL(fileURLWithPath: candidatePath).resolvingSymlinksInPath()
        let infoURL = candidateURL.appendingPathComponent("Contents/Info.plist")
        let info = try XCTUnwrap(try PropertyListSerialization.propertyList(from: Data(contentsOf: infoURL), format: nil) as? [String: Any])
        let identifier = try XCTUnwrap(info["CFBundleIdentifier"] as? String)
        guard !NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == identifier }) else {
            throw XCTSkip("Close the existing DiskHog instance before starting release acceptance")
        }

        let started = Date()
        let app = XCUIApplication()
        candidateApp = app
        app.launchArguments = []
        app.launchEnvironment["DISKHOG_UI_TESTING"] = "0"
        app.launch()
        let runningApp = try XCTUnwrap(NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == identifier })
        XCTAssertEqual(runningApp.bundleURL?.resolvingSymlinksInPath(), candidateURL)
        print("RELEASE_ACCEPTANCE_PID=\(runningApp.processIdentifier)")

        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 10), "发行应用的菜单栏入口未出现")
        statusItem.click()
        return (app, started)
    }

    func testSignedCandidatePermissionOnboardingWhenDenied() throws {
        let (app, _) = try launchCandidate()
        guard app.buttons["checkPermissionButton"].waitForExistence(timeout: 5) else {
            if app.buttons["refreshButton"].exists {
                throw XCTSkip("Candidate is showing disk usage; denied-state acceptance does not apply")
            }
            XCTFail("权限引导和磁盘占用均不可见；按钮：\(app.buttons.allElementsBoundByIndex.map(\.identifier))")
            return
        }
        let content = app.scrollViews.firstMatch
        XCTAssertTrue(content.exists)
        for identifier in ["openPermissionSettingsButton", "revealApplicationButton", "checkPermissionButton"] {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.isHittable, identifier)
            XCTAssertTrue(content.frame.contains(button.frame), "权限操作不应超出可见范围：\(identifier)")
        }
        let screenshot = XCTAttachment(screenshot: content.screenshot())
        screenshot.name = "Release permission onboarding"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testSignedCandidateScansRealHomeAndSavesSnapshot() throws {
        let (app, started) = try launchCandidate()
        let permissionButton = app.buttons["检查权限"]
        let refreshButton = app.buttons["refreshButton"]
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            permissionButton.exists || app.alerts.firstMatch.exists ||
                (refreshButton.exists && refreshButton.isEnabled)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 600), .completed, "真实主目录扫描未在十分钟内完成")
        XCTAssertFalse(permissionButton.exists, "当前签名构建未通过真实完整磁盘访问检测")
        XCTAssertFalse(app.alerts.firstMatch.exists, "真实扫描出现错误提示")
        XCTAssertTrue(app.descendants(matching: .any)["diskItemsList"].exists, "没有显示真实扫描结果")
        let warning = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "警告：")).firstMatch
        XCTAssertFalse(warning.exists, "真实扫描未完整完成或历史保存失败")

        let storageURL = try XCTUnwrap(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first)
            .appendingPathComponent("DiskHog", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: storageURL, includingPropertiesForKeys: [.contentModificationDateKey])
        let recentFiles = try files.filter { url in
            guard url.pathExtension == "json" else { return false }
            return try (url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? .distantPast) >= started
        }
        let snapshotFile = try XCTUnwrap(recentFiles.first, "完整扫描没有生成新的快照文件")
        let snapshot = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: snapshotFile)) as? [String: Any])
        let items = try XCTUnwrap(snapshot["topItems"] as? [[String: Any]])
        XCTAssertFalse(items.isEmpty)
        XCTAssertLessThanOrEqual(items.count, 20)
        XCTAssertTrue(items.allSatisfy { $0["children"] == nil })
        print("RELEASE_ACCEPTANCE_COMPLETE: \(items.count) snapshot items; \(Date().timeIntervalSince(started)) seconds")
    }
}

extension DiskHogUITests {
    func testPinnedScanComparesManualResultsAndRestoresDailyMode() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-growth", "--ui-testing-growth-pin", "--ui-testing-minimum-width"])
        waitForMainWindow()
        XCTAssertTrue(element("growthBaselineNotice").waitForExistence(timeout: 5))
        app.buttons["growthPin"].click()
        XCTAssertTrue(element("growthPinWaiting").waitForExistence(timeout: 5))
        app.buttons["growthScanButton"].click()
        let delta = element("growthPinDelta")
        XCTAssertTrue(delta.waitForExistence(timeout: 5))
        XCTAssertTrue(delta.label.contains("+2") || (delta.value as? String)?.contains("+2") == true)
        app.scrollViews.firstMatch.swipeUp()
        let row = app.buttons["growthRow.Build"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue((row.value as? String)?.contains("200%") == true)
        XCTAssertTrue(app.buttons["growthExportCSV"].isEnabled)
        row.click()
        XCTAssertTrue(element("growthPinBefore").waitForExistence(timeout: 5))
        XCTAssertTrue(element("growthPinAfter").exists)
        XCTAssertFalse(element("growthDetailDailyChange").exists)
        let detail = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        detail.name = "Pinned comparison"
        detail.lifetime = .keepAlways
        add(detail)
        app.buttons["完成"].click()
        element("目录浏览").click()
        XCTAssertTrue(element("growthDirectoryList").waitForExistence(timeout: 5))
        XCTAssertTrue(delta.exists)
        let tree = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        tree.name = "Pinned directory tree"
        tree.lifetime = .keepAlways
        add(tree)
        app.buttons["上次"].firstMatch.click()
        app.buttons["growthResumePin"].click()
        XCTAssertTrue(delta.waitForExistence(timeout: 5))
        app.buttons["growthClearPin"].click()
        XCTAssertTrue(app.buttons["growthPin"].waitForExistence(timeout: 5))
        XCTAssertFalse(delta.exists)
    }

    func testRecentSpikeFilterFindsEarlierJumpWithFlatLatestComparison() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-growth", "--ui-testing-growth-projects",
                        "--ui-testing-minimum-width"])
        waitForMainWindow()
        app.buttons["上次"].firstMatch.click()
        app.scrollViews.firstMatch.swipeUp()
        let spike = app.buttons["近期突增"]
        XCTAssertTrue(spike.waitForExistence(timeout: 5))
        spike.click()
        let build = app.buttons["growthRow.Build"]
        XCTAssertTrue(build.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["growthRow.Xcode 构建与设备支持"].exists)
        XCTAssertTrue((build.value as? String)?.contains("近期突增") == true)
        build.click()
        XCTAssertTrue(element("growthPattern").waitForExistence(timeout: 5))
        let peak = element("growthPeakInterval")
        XCTAssertTrue(peak.label.contains("+3") || (peak.value as? String)?.contains("+3") == true)
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "Recent growth and largest increase"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["完成"].click()
    }

    func testProjectHistoryForecastAndGrowthWatch() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-growth", "--ui-testing-growth-projects"])
        waitForMainWindow()
        XCTAssertTrue(element("capacityForecastStatus").waitForExistence(timeout: 5))
        app.scrollViews.firstMatch.swipeUp()
        XCTAssertTrue(app.buttons["growthExportCSV"].isEnabled)
        app.buttons["growthRow.Xcode 构建与设备支持"].click()
        XCTAssertTrue(app.staticTexts["Demo"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("growthPattern").exists)
        XCTAssertTrue(app.staticTexts["Client"].exists)
        app.buttons["watch.owner:tool:xcode"].click()
        app.buttons["saveGrowthWatch"].click()
        app.buttons["完成"].click()
        app.buttons["growthInbox"].click()
        XCTAssertTrue(app.buttons["watch.owner:tool:xcode"].waitForExistence(timeout: 5))
    }

    func testGrowthRateSortAndDailyChangeUseSelectedBaseline() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-growth", "--ui-testing-minimum-width"])
        waitForMainWindow()
        app.buttons["上次"].firstMatch.click()
        app.scrollViews.firstMatch.swipeUp()
        let editor = app.buttons["growthRow.示例编辑器"]
        let cache = app.buttons["growthRow.示例缓存"]
        let rate = app.buttons["growthSortRate"]
        XCTAssertTrue(cache.waitForExistence(timeout: 5))
        XCTAssertLessThan(editor.frame.minY, cache.frame.minY)
        rate.click()
        XCTAssertLessThan(cache.frame.minY, editor.frame.minY)
        XCTAssertTrue((cache.value as? String)?.contains("100%") == true)
        let ranking = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        ranking.name = "Growth rankings at minimum width"
        ranking.lifetime = .keepAlways
        add(ranking)
        rate.click()
        XCTAssertLessThan(editor.frame.minY, cache.frame.minY)
        cache.click()
        let daily = app.staticTexts["growthDetailDailyChange"]
        XCTAssertTrue(daily.waitForExistence(timeout: 5))
        XCTAssertTrue(element("growthPatternInsufficient").exists)
        XCTAssertTrue(daily.label.contains("100") || (daily.value as? String)?.contains("100") == true)
        app.buttons["完成"].click()
        app.scrollViews.firstMatch.swipeDown()
        app.buttons["growthBaseline7Days"].click()
        app.scrollViews.firstMatch.swipeUp()
        XCTAssertTrue((cache.value as? String)?.contains("300%") == true)
    }

    func testFirstScanFailureShowsAllPathsAndUnvisitedRoot() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-growth", "--ui-testing-partial-scan", "--ui-testing-empty-statistics"])
        waitForMainWindow()
        let details = app.buttons["查看本次扫描明细"]
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        let fourthPath = app.staticTexts["/Applications/Sample-4.app"]
        XCTAssertFalse(fourthPath.exists)
        details.click()
        XCTAssertTrue(app.staticTexts["/Users/demo · 已完成"].exists)
        XCTAssertTrue(app.staticTexts["/Library · 未开始"].exists)
        app.buttons["/Applications · 部分读取（4 项）"].click()
        XCTAssertTrue(fourthPath.waitForExistence(timeout: 5))
        let diagnostic = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        diagnostic.name = "Partial scan by root"
        diagnostic.lifetime = .keepAlways
        add(diagnostic)
        details.click()
        XCTAssertFalse(fourthPath.exists)
        XCTAssertTrue(element("growthEmptyState").exists)
    }

    func testGrowthDashboardShowsChangesAndApplicationDetail() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-growth"])
        waitForMainWindow()
        XCTAssertTrue(element("growthHeader").waitForExistence(timeout: 5))
        XCTAssertTrue(element("growthTrendChart").exists)
        app.scrollViews.firstMatch.swipeUp()
        let appRow = app.buttons["growthRow.示例编辑器"]
        XCTAssertTrue(appRow.waitForExistence(timeout: 5))
        let overview = XCTAttachment(screenshot: app.screenshot())
        overview.name = "Growth dashboard"
        overview.lifetime = .keepAlways
        add(overview)
        appRow.click()
        XCTAssertTrue(element("growthDetail").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["关联目录"].exists)
        let detail = XCTAttachment(screenshot: app.screenshot())
        detail.name = "Application growth detail"
        detail.lifetime = .keepAlways
        add(detail)
        app.buttons["完成"].click()
    }

    func testGrowthDirectoryAndRecordingSettings() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-growth"])
        waitForMainWindow()
        element("目录浏览").click()
        XCTAssertTrue(element("growthDirectoryList").waitForExistence(timeout: 5))
        let directories = XCTAttachment(screenshot: app.screenshot())
        directories.name = "Directory growth"
        directories.lifetime = .keepAlways
        add(directories)
        element("设置").click()
        XCTAssertTrue(element("growthSettings").waitForExistence(timeout: 5))
        XCTAssertTrue(element("automaticRecordingToggle").exists)
        XCTAssertFalse(element("launchAtLoginToggle").isEnabled)
        let settings = XCTAttachment(screenshot: app.screenshot())
        settings.name = "Daily recording settings"
        settings.lifetime = .keepAlways
        add(settings)
    }

    func testGrowthEmptyStateDoesNotInventData() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-growth", "--ui-testing-empty-statistics"])
        waitForMainWindow()
        XCTAssertTrue(element("growthEmptyState").waitForExistence(timeout: 5))
        XCTAssertTrue(element("analysisCapacity").waitForExistence(timeout: 5))
        XCTAssertFalse(element("growthTrendChart").exists)
        XCTAssertFalse(app.buttons["growthScanButton"].isEnabled)
    }

    func testReopeningMenuAndAnalysisRefreshesCapacityWithTodaysBaseline() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-menu-bar", "--ui-testing-growth"])
        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))
        let menuCapacity = app.staticTexts["menuCapacity"]
        func reading(_ element: XCUIElement) -> String {
            let text = element.value as? String ?? element.label
            // Both surfaces format the same byte value. The menu adds a localized prefix.
            return text.filter(\.isNumber)
        }
        func waitForChange(_ element: XCUIElement, from old: String) {
            XCTAssertFalse(old.isEmpty)
            let changed = NSPredicate { _, _ in
                guard element.exists else { return false }
                let new = reading(element)
                return !new.isEmpty && new != old
            }
            let expectation = XCTNSPredicateExpectation(predicate: changed, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
        }

        statusItem.click()
        XCTAssertTrue(menuCapacity.waitForExistence(timeout: 5))
        let firstMenu = reading(menuCapacity)
        statusItem.click()
        XCTAssertFalse(menuCapacity.isHittable)
        statusItem.click()
        waitForChange(menuCapacity, from: firstMenu)

        let openButton = app.buttons["openGrowthAnalysis"]
        openButton.click()
        let analysis = app.windows["DiskHog 空间变化"]
        let capacity = analysis.staticTexts["analysisCapacity"]
        XCTAssertTrue(capacity.waitForExistence(timeout: 5))
        XCTAssertTrue(element("growthTrendChart").exists)
        analysis.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertFalse(analysis.exists)
        if !openButton.isHittable { statusItem.click() }
        XCTAssertTrue(menuCapacity.waitForExistence(timeout: 5))
        let beforeReopening = reading(menuCapacity)
        openButton.click()
        waitForChange(capacity, from: beforeReopening)
        let reopened = XCTAttachment(screenshot: analysis.screenshot())
        reopened.name = "Current capacity after reopening with today's baseline"
        reopened.lifetime = .keepAlways
        add(reopened)
        XCTAssertTrue(element("growthTrendChart").exists)
    }

    func testGrowthMenuBarSummaryAndControls() throws {
        relaunch(with: ["--ui-testing", "--ui-testing-menu-bar", "--ui-testing-growth"])
        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5), app.debugDescription)
        statusItem.click()

        let openButton = app.buttons["openGrowthAnalysis"]
        XCTAssertTrue(openButton.waitForExistence(timeout: 5), "菜单栏应显示打开空间分析按钮")
        let updateButton = app.buttons["checkForUpdatesButton"]
        XCTAssertTrue(updateButton.exists, "菜单栏应提供检查更新入口")
        XCTAssertFalse(updateButton.isEnabled, "UI 测试不应启动更新网络请求")
        let menuScreenshot = XCTAttachment(
            screenshot: app.windows.firstMatch.exists ? app.windows.firstMatch.screenshot() : app.screenshot()
        )
        menuScreenshot.name = "Growth menu bar summary"
        menuScreenshot.lifetime = .keepAlways
        add(menuScreenshot)
    }
}
