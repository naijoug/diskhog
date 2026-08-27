//
//  DiskHogUITests.swift
//  DiskHogUITests
//
//  Created on 2025-11-18.
//

import XCTest

/// UI 测试套件，测试 DiskHog 应用的用户界面交互
final class DiskHogUITests: XCTestCase {
    
    var app: XCUIApplication!
    
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIApplication().terminate()
        XCUIApplication(bundleIdentifier: "com.apple.systempreferences").terminate()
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
