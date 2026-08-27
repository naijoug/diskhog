//
//  DiskItemRow.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import SwiftUI

/// 磁盘项目行视图组件
struct DiskItemRow: View {
    // MARK: - Properties
    
    /// 要显示的磁盘项目
    let item: DiskItem
    
    /// 总大小（用于计算百分比）
    let totalSize: Int64
    
    /// 导航到项目的回调
    var onNavigate: ((DiskItem) -> Void)?
    
    // MARK: - Computed Properties
    
    /// 计算占用百分比
    private var percentage: Double {
        guard totalSize > 0 else { return 0.0 }
        return (Double(item.size) / Double(totalSize)) * 100.0
    }
    
    // MARK: - Body
    
	    var body: some View {
	        if item.isDirectory {
	            rowContent
	                .frame(maxWidth: .infinity, alignment: .leading)
	                .contentShape(Rectangle())
	                .onTapGesture {
	                    onNavigate?(item)
	                }
	                .accessibilityElement(children: .combine)
	                .accessibilityIdentifier("diskItem.\(item.name)")
	                .accessibilityLabel("文件夹：\(item.name)")
	                .accessibilityValue("大小 \(formatBytes(item.size))，占用 \(String(format: "%.1f", percentage))%")
	                .accessibilityHint("进入此文件夹")
	                .accessibilityAddTraits(.isButton)
	                .accessibilityAction {
	                    onNavigate?(item)
	                }
	        } else {
            rowContent
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("diskItem.\(item.name)")
                .accessibilityLabel("文件：\(item.name)")
                .accessibilityValue("大小 \(formatBytes(item.size))，占用 \(String(format: "%.1f", percentage))%")
        }
    }

    private var rowContent: some View {
        HStack(spacing: 12) {
            // 图标
            Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
                .foregroundColor(item.isDirectory ? .blue : .gray)
                .font(.title3)
                .accessibilityHidden(true)
            
            // 名称和路径
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.body)
                    .lineLimit(1)
                
                Text(item.path.path)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // 大小和百分比
            VStack(alignment: .trailing, spacing: 4) {
                Text(formatBytes(item.size))
                    .font(.body)
                    .fontWeight(.medium)
                
                Text(String(format: "%.1f%%", percentage))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
    
    // MARK: - Helper Methods
    
    /// 格式化字节为可读格式
    /// - Parameter bytes: 字节数
    /// - Returns: 格式化后的字符串（如 "1.5 GB"）
    private func formatBytes(_ bytes: Int64) -> String {
        let kb: Double = 1024
        let mb: Double = kb * 1024
        let gb: Double = mb * 1024
        let tb: Double = gb * 1024
        
        let bytesDouble = Double(bytes)
        
        if bytesDouble >= tb {
            return String(format: "%.2f TB", bytesDouble / tb)
        } else if bytesDouble >= gb {
            return String(format: "%.2f GB", bytesDouble / gb)
        } else if bytesDouble >= mb {
            return String(format: "%.2f MB", bytesDouble / mb)
        } else if bytesDouble >= kb {
            return String(format: "%.2f KB", bytesDouble / kb)
        } else {
            return "\(bytes) B"
        }
    }
}

// MARK: - Preview

#Preview {
    VStack {
        DiskItemRow(
            item: DiskItem(
                name: "Documents",
                path: URL(fileURLWithPath: "/Users/test/Documents"),
                size: 1_500_000_000,
                isDirectory: true,
                lastModified: Date()
            ),
            totalSize: 10_000_000_000
        )
        
        DiskItemRow(
            item: DiskItem(
                name: "large-file.zip",
                path: URL(fileURLWithPath: "/Users/test/large-file.zip"),
                size: 500_000_000,
                isDirectory: false,
                lastModified: Date()
            ),
            totalSize: 10_000_000_000
        )
    }
    .padding()
}
