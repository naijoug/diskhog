//
//  WelcomeView.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import SwiftUI
import AppKit

/// 欢迎视图，显示首次启动引导和权限请求
struct WelcomeView: View {
    @Binding var hasPermission: Bool
    @State private var isCheckingPermission = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // 应用图标和标题
                VStack(spacing: 12) {
                    Image(systemName: "externaldrive.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.blue)
                        .accessibilityLabel("DiskHog 应用图标")

                    Text("欢迎使用 DiskHog")
                        .font(.title)
                        .fontWeight(.bold)

                    Text("Find what's hogging your disk")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 24)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("欢迎使用 DiskHog，查找占用磁盘空间的文件")

                Divider()
                    .padding(.horizontal)

                // 权限说明
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "lock.shield.fill")
                            .font(.title2)
                            .foregroundColor(.orange)
                            .accessibilityLabel("权限图标")

                        VStack(alignment: .leading, spacing: 4) {
                            Text("需要完全磁盘访问权限")
                                .font(.body)
                                .fontWeight(.semibold)

                            Text("DiskHog 需要访问您的文件系统以分析磁盘占用情况。")
                                .font(.body)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("需要完全磁盘访问权限。DiskHog 需要访问您的文件系统以分析磁盘占用情况。")

                    VStack(alignment: .leading, spacing: 8) {
                        Text("如何授予权限：")
                            .font(.subheadline)
                            .fontWeight(.semibold)

                        VStack(alignment: .leading, spacing: 6) {
                            PermissionStep(number: 1, text: "点击下方按钮打开系统设置")
                            PermissionStep(number: 2, text: "在\"隐私与安全性\"中选择\"完全磁盘访问权限\"")
                            PermissionStep(number: 3, text: "点击\"+\"添加当前 DiskHog 应用，再启用开关")
                            PermissionStep(number: 4, text: "返回并检查权限；若系统提示，请退出并重新打开应用")
                        }
                        .padding(.leading, 8)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("如何授予权限：第一步，点击下方按钮打开系统设置。第二步，在隐私与安全性中选择完全磁盘访问权限。第三步，点击加号添加当前 DiskHog 应用，再启用开关。第四步，返回并检查权限；若系统提示，请退出并重新打开应用。")
                }
                .padding(.horizontal, 24)

                // 操作按钮
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Button(action: openSystemPreferences) {
                            HStack {
                                Image(systemName: "gear")
                                Text("打开系统设置")
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .accessibilityIdentifier("openPermissionSettingsButton")
                        .accessibilityLabel("打开系统设置")
                        .accessibilityHint("打开系统设置以授予完全磁盘访问权限")

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                        } label: {
                            Label("显示应用位置", systemImage: "folder")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .help(Bundle.main.bundleURL.path)
                        .accessibilityIdentifier("revealApplicationButton")
                        .accessibilityHint("在访达中选中当前运行的 DiskHog 应用")
                    }

                    Button(action: checkPermission) {
                        HStack {
                            if isCheckingPermission {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .frame(width: 16, height: 16)
                                    .accessibilityLabel("正在检查")
                            } else {
                                Image(systemName: "checkmark.circle")
                            }
                            Text(isCheckingPermission ? "检查中..." : "检查权限")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(isCheckingPermission)
                    .accessibilityIdentifier("checkPermissionButton")
                    .accessibilityLabel(isCheckingPermission ? "正在检查权限" : "检查权限")
                    .accessibilityHint("检查是否已授予完全磁盘访问权限")
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .frame(width: 500, height: 600)
    }
    
    /// 打开系统偏好设置的隐私与安全性页面
    private func openSystemPreferences() {
        // macOS 13+ 使用新的系统设置 URL scheme
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
    
    /// 检查是否有完全磁盘访问权限
    private func checkPermission() {
        isCheckingPermission = true
        
        // 延迟检查，给用户时间授予权限
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            hasPermission = PermissionManager.shared.hasFullDiskAccess()
            isCheckingPermission = false
            
            if hasPermission {
                // 保存首次启动标记
                UserDefaults.standard.set(true, forKey: "hasCompletedFirstLaunch")
            }
        }
    }
}

/// 权限步骤视图组件
struct PermissionStep: View {
    let number: Int
    let text: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(number).")
                .font(.body)
                .foregroundColor(.secondary)
                .frame(width: 20, alignment: .leading)
            
            Text(text)
                .font(.body)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("第 \(number) 步：\(text)")
    }
}

#Preview {
    WelcomeView(hasPermission: .constant(false))
}
