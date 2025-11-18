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
        VStack(spacing: 24) {
            // 应用图标和标题
            VStack(spacing: 12) {
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: 64))
                    .foregroundColor(.blue)
                
                Text("欢迎使用 DiskHog")
                    .font(.title)
                    .fontWeight(.bold)
                
                Text("Find what's hogging your disk")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(.top, 32)
            
            Divider()
                .padding(.horizontal)
            
            // 权限说明
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "lock.shield.fill")
                        .font(.title2)
                        .foregroundColor(.orange)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("需要完全磁盘访问权限")
                            .font(.headline)
                        
                        Text("DiskHog 需要访问您的文件系统以分析磁盘占用情况。")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("如何授予权限：")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    
                    VStack(alignment: .leading, spacing: 6) {
                        PermissionStep(number: 1, text: "点击下方按钮打开系统设置")
                        PermissionStep(number: 2, text: "在\"隐私与安全性\"中选择\"完全磁盘访问权限\"")
                        PermissionStep(number: 3, text: "找到 DiskHog 并启用开关")
                        PermissionStep(number: 4, text: "返回此应用并点击\"检查权限\"")
                    }
                    .padding(.leading, 8)
                }
            }
            .padding(.horizontal, 24)
            
            Spacer()
            
            // 操作按钮
            VStack(spacing: 12) {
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
                
                Button(action: checkPermission) {
                    HStack {
                        if isCheckingPermission {
                            ProgressView()
                                .scaleEffect(0.8)
                                .frame(width: 16, height: 16)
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
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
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
    }
}

#Preview {
    WelcomeView(hasPermission: .constant(false))
}
