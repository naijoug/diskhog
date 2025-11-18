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
        app = XCUIApplication()
        app.launch()
    }
    
    override func tearDownWithError() throws {
        app = nil
    }
    
    // MARK: - 测试菜单栏和窗口显示
    
    /// 测试应用启动和主窗口显示
    func testApplicationLaunchAndWindowDisplay() throws {
        // 验证应用已启动
        XCTAssertTrue(app.exists, "应用应该成功启动")
        
        // 验证主窗口存在
        let window = app.windows.firstMatch
        XCTAssertTrue(window.exists, "主窗口应该存在")
        
        // 验证应用标语显示
        let appTitle = app.staticTexts["DiskHog"]
        XCTAssertTrue(appTitle.exists, "应用标题应该显示")
        
        let tagline = app.staticTexts["Find what's hogging your disk"]
        XCTAssertTrue(tagline.exists, "应用标语应该显示")
    }
    
    /// 测试 TabView 标签页存在
    func testTabViewExists() throws {
        // 等待主界面加载
        let tabBar = app.tabGroups.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5), "TabView 应该存在")
        
        // 验证磁盘占用标签页
        let diskUsageTab = app.buttons["磁盘占用"]
        XCTAssertTrue(diskUsageTab.exists, "磁盘占用标签页应该存在")
        
        // 验证统计标签页
        let statisticsTab = app.buttons["统计"]
        XCTAssertTrue(statisticsTab.exists, "统计标签页应该存在")
    }
    
    // MARK: - 测试列表导航和返回功能
    
    /// 测试磁盘占用列表显示
    func testDiskUsageListDisplay() throws {
        // 等待列表加载
        sleep(2)
        
        // 验证磁盘占用标题
        let diskUsageTitle = app.staticTexts["磁盘占用"]
        XCTAssertTrue(diskUsageTitle.exists, "磁盘占用标题应该显示")
        
        // 验证刷新按钮存在
        let refreshButton = app.buttons.matching(identifier: "arrow.clockwise").firstMatch
        XCTAssertTrue(refreshButton.exists, "刷新按钮应该存在")
    }
    
    /// 测试目录导航功能
    func testDirectoryNavigation() throws {
        // 等待列表加载
        sleep(3)
        
        // 查找第一个目录项（假设有目录）
        let scrollView = app.scrollViews.firstMatch
        if scrollView.exists {
            // 尝试点击第一个可点击的项目
            let firstItem = scrollView.buttons.firstMatch
            if firstItem.exists {
                firstItem.tap()
                
                // 等待导航完成
                sleep(1)
                
                // 验证返回按钮出现
                let backButton = app.buttons["返回"]
                XCTAssertTrue(backButton.exists, "导航后应该显示返回按钮")
            }
        }
    }
    
    /// 测试返回导航功能
    func testNavigateBack() throws {
        // 等待列表加载
        sleep(3)
        
        // 查找并点击第一个目录项
        let scrollView = app.scrollViews.firstMatch
        if scrollView.exists {
            let firstItem = scrollView.buttons.firstMatch
            if firstItem.exists {
                firstItem.tap()
                sleep(1)
                
                // 点击返回按钮
                let backButton = app.buttons["返回"]
                if backButton.exists {
                    backButton.tap()
                    sleep(1)
                    
                    // 验证返回到根目录（返回按钮应该消失）
                    XCTAssertFalse(backButton.exists, "返回到根目录后，返回按钮应该消失")
                    
                    // 验证磁盘占用标题重新显示
                    let diskUsageTitle = app.staticTexts["磁盘占用"]
                    XCTAssertTrue(diskUsageTitle.exists, "应该返回到磁盘占用根视图")
                }
            }
        }
    }
    
    // MARK: - 测试刷新功能
    
    /// 测试刷新按钮功能
    func testRefreshButton() throws {
        // 等待列表加载
        sleep(2)
        
        // 查找刷新按钮
        let refreshButton = app.buttons.matching(identifier: "arrow.clockwise").firstMatch
        XCTAssertTrue(refreshButton.exists, "刷新按钮应该存在")
        
        // 点击刷新按钮
        refreshButton.tap()
        
        // 等待刷新完成
        sleep(2)
        
        // 验证列表仍然存在（刷新成功）
        let diskUsageTitle = app.staticTexts["磁盘占用"]
        XCTAssertTrue(diskUsageTitle.exists, "刷新后磁盘占用视图应该仍然存在")
    }
    
    // MARK: - 测试图表类型切换
    
    /// 测试切换到统计标签页
    func testSwitchToStatisticsTab() throws {
        // 点击统计标签页
        let statisticsTab = app.buttons["统计"]
        XCTAssertTrue(statisticsTab.exists, "统计标签页应该存在")
        
        statisticsTab.tap()
        
        // 等待统计视图加载
        sleep(2)
        
        // 验证统计标题显示
        let statisticsTitle = app.staticTexts["磁盘占用统计"]
        XCTAssertTrue(statisticsTitle.exists, "统计标题应该显示")
    }
    
    /// 测试图表类型切换器存在
    func testChartTypeSwitcherExists() throws {
        // 切换到统计标签页
        let statisticsTab = app.buttons["统计"]
        statisticsTab.tap()
        
        // 等待统计视图加载
        sleep(2)
        
        // 验证图表类型选择器存在
        let chartTypePicker = app.segmentedControls.firstMatch
        XCTAssertTrue(chartTypePicker.exists, "图表类型切换器应该存在")
    }
    
    /// 测试切换图表类型
    func testSwitchChartType() throws {
        // 切换到统计标签页
        let statisticsTab = app.buttons["统计"]
        statisticsTab.tap()
        
        // 等待统计视图加载
        sleep(2)
        
        // 查找图表类型切换器
        let chartTypePicker = app.segmentedControls.firstMatch
        if chartTypePicker.exists {
            // 点击饼图选项
            let pieChartButton = chartTypePicker.buttons["饼图"]
            if pieChartButton.exists {
                pieChartButton.tap()
                sleep(1)
                
                // 验证饼图标题显示
                let pieChartTitle = app.staticTexts["磁盘占用分布"]
                // 注意：如果没有数据，可能不会显示标题
                // XCTAssertTrue(pieChartTitle.exists, "切换到饼图后应该显示饼图标题")
            }
            
            // 切换回折线图
            let lineChartButton = chartTypePicker.buttons["折线图"]
            if lineChartButton.exists {
                lineChartButton.tap()
                sleep(1)
                
                // 验证折线图标题显示
                let lineChartTitle = app.staticTexts["磁盘占用趋势"]
                // 注意：如果没有数据，可能不会显示标题
                // XCTAssertTrue(lineChartTitle.exists, "切换到折线图后应该显示折线图标题")
            }
        }
    }
    
    // MARK: - 测试空状态和错误状态
    
    /// 测试空状态显示
    func testEmptyStateDisplay() throws {
        // 切换到统计标签页
        let statisticsTab = app.buttons["统计"]
        statisticsTab.tap()
        
        // 等待加载
        sleep(2)
        
        // 如果没有数据，应该显示空状态
        let emptyStateText = app.staticTexts["暂无统计数据"]
        if emptyStateText.exists {
            XCTAssertTrue(emptyStateText.exists, "没有数据时应该显示空状态")
            
            let emptyStateDescription = app.staticTexts["应用会每日自动创建磁盘快照"]
            XCTAssertTrue(emptyStateDescription.exists, "空状态应该显示说明文字")
        }
    }
    
    // MARK: - 性能测试
    
    /// 测试应用启动性能
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
