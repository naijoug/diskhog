import SwiftUI

struct RecordingSettingsView: View {
    @ObservedObject var recording: SnapshotScheduler
    @ObservedObject var settings: RecordingSettings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Card 1: Daily Automatic Recording
                VStack(alignment: .leading, spacing: 12) {
                    GrowthSectionHeader(
                        icon: "clock.badge.checkmark.fill",
                        color: .accentColor,
                        title: "自动采集",
                        tooltip: "管理每日后台自动采集与登录自启设置，持续沉淀每日目录变化基准。"
                    )

                    Divider().opacity(0.6)

                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text("每日自动记录")
                            .font(.system(size: 13.5, weight: .medium))
                            .lineLimit(1)
                        GrowthInfoHint(text: "在每日首次唤醒或使用电脑时自动保存一份完整容量基准。")
                        Spacer()
                        Toggle("每日自动记录", isOn: Binding(get: { recording.automaticEnabled }, set: recording.setAutomaticEnabled))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .accessibilityIdentifier("automaticRecordingToggle")
                    }

                    Divider().opacity(0.6)

                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: "power.circle")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text("登录时启动")
                            .font(.system(size: 13.5, weight: .medium))
                            .lineLimit(1)
                        GrowthInfoHint(text: "登录、唤醒或跨日使用时自动检查今日记录。关闭分析窗口不影响后台记录；退出 DiskHog 后停止，下次登录重新启动。")
                        Spacer()
                        Toggle("登录时启动", isOn: Binding(get: { settings.loginEnabled }, set: settings.setLoginEnabled))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .disabled(AppEnvironment.isUITesting)
                            .accessibilityIdentifier("launchAtLoginToggle")
                    }

                    if settings.needsApproval {
                        HStack {
                            Image(systemName: "exclamationmark.shield.fill")
                                .foregroundStyle(.orange)
                            Text("需在系统设置允许后台启动")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("前往设置") {
                                settings.openLoginSettings()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("打开 macOS 系统设置以允许 DiskHog 登录项后台启动")
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    if let error = settings.error {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Card 2: Scan Scope & Measurement
                VStack(alignment: .leading, spacing: 12) {
                    GrowthSectionHeader(
                        icon: "folder.badge.gearshape",
                        color: .cyan,
                        title: "扫描范围",
                        tooltip: "按文件已分配空间统计（避免稀疏文件虚高）；≥ 20 MB 大目录自动下探至第 8 层热点。权限不足或扫描中断不会保存历史。"
                    )

                    Divider().opacity(0.6)

                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: "house.fill")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text("默认目录")
                            .font(.system(size: 13.5, weight: .medium))
                            .lineLimit(1)
                        GrowthInfoHint(text: "默认覆盖当前用户目录（含隐藏文件与 ~/Library）及 /Applications；不含其他用户、系统保护区与外接盘。")
                        Spacer()
                        HStack(spacing: 6) {
                            Label("~", systemImage: "house.fill")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                                .help("当前用户主目录（包括隐藏项目与 ~/Library）")
                            Label("/Applications", systemImage: "app.badge.fill")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                                .help("已安装应用程序目录")
                        }
                    }

                    Divider().opacity(0.6)

                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: "building.columns")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text("系统 /Library")
                            .font(.system(size: 13.5, weight: .medium))
                            .lineLimit(1)
                        GrowthInfoHint(text: "包含系统级共享数据目录（/Library）。范围变更后可手动扫描预览，新口径的每日基准从次日自动建立。")
                        Spacer()
                        Toggle("系统 /Library", isOn: Binding(
                            get: { recording.includesSharedLibrary },
                            set: recording.setIncludesSharedLibrary
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(recording.isScanning)
                        .accessibilityIdentifier("sharedLibraryToggle")
                    }

                    Divider().opacity(0.6)

                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: "memorychip")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text("用户缓存 /var/folders")
                            .font(.system(size: 13.5, weight: .medium))
                            .lineLimit(1)
                        GrowthInfoHint(text: "覆盖当前用户的 DARWIN_USER_CACHE_DIR 与 TEMP_DIR（如 Xcode/Clang 编译缓存、Metal 与 Electron 临时文件）。变更后会建立新口径对比基准。")
                        Spacer()
                        Toggle("用户缓存 /var/folders", isOn: Binding(
                            get: { recording.includesUserCaches },
                            set: recording.setIncludesUserCaches
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(recording.isScanning)
                        .accessibilityIdentifier("userCachesToggle")
                    }
                }
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Card 3: History Retention
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        GrowthSectionHeader(
                            icon: "archivebox.fill",
                            color: .indigo,
                            title: "历史保留",
                            badge: "本地 90 天",
                            tooltip: "所有历史快照仅保存在本机 Application Support/DiskHog，自动保留最近 90 天；手动扫描不会覆盖每日自动基准。"
                        )
                        Spacer()
                    }

                    Divider().opacity(0.6)

                    HStack(spacing: 14) {
                        Label("不覆盖日基准", systemImage: "calendar.badge.checkmark")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("每日自动基准独立保存，不被手动扫描覆盖；支持较上次、7 天、30 天及自选基准日对比。")
                        Label("4 类自动归属", systemImage: "square.grid.2x2")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("自动归类为应用、开发、残留、个人四大类，历史快照直接兼容无需重扫。")
                        Label("单链去重", systemImage: "arrow.triangle.merge")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("自动折叠单链父子目录，直接定位最深层增长热点。")
                        Spacer()
                    }
                }
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
            .padding(20)
        }
        .accessibilityIdentifier("growthSettings")
    }
}
