import Foundation

struct SpaceOwnerMatch: Sendable {
    let id: String
    let name: String
    let category: SpaceCategory
    let bundleID: String?
    let appBundlePath: String?
    let reason: String
}

struct SpaceAttributionClassifier {
    private static let appDiscoveryLock = NSLock()
    private static var cachedSystemApps: [InstalledApplication]?

    private static let libraryBuckets: Set<String> = [
        "Application Support", "Caches", "Containers", "Group Containers",
        "Logs", "Preferences", "Saved Application State", "WebKit",
        "HTTPStorages", "Cookies", "Developer", "Daemon Containers"
    ]
    private static let vendorWrappers: Set<String> = ["Google", "Microsoft", "JetBrains", "Adobe", "Mozilla"]
    private static let projectContainers: Set<String> = ["Workspace", "Projects", "Code", "Repos"]
    private static let residueBuckets: Set<String> = [
        "Application Support", "Caches", "Containers", "Group Containers",
        "Saved Application State", "Logs", "WebKit", "HTTPStorages"
    ]

    let homePath: String
    let rootSet: Set<String>
    let childrenByParent: [String: [String]]
    let snapshotAppsByID: [String: InstalledApplication]
    let snapshotAppsByPath: [String: InstalledApplication]
    let appsByName: [String: [InstalledApplication]]
    let allAppsSortedByBundleLen: [InstalledApplication]

    private var userLibrary: String { homePath + "/Library" }

    static func discoveredSystemApplications() -> [InstalledApplication] {
        appDiscoveryLock.lock()
        if let cached = cachedSystemApps {
            appDiscoveryLock.unlock()
            return cached
        }
        appDiscoveryLock.unlock()

        let fm = FileManager()
        let homeApps = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        let searchRoots = [
            "/Applications",
            homeApps,
            "/System/Applications",
            "/System/Volumes/Preboot/Cryptexes/App/System/Applications"
        ]
        var found: [InstalledApplication] = []
        var seenPaths: Set<String> = []

        func scanShallow(_ directory: String, depth: Int) {
            let url = URL(fileURLWithPath: directory)
            guard let items = try? fm.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                return
            }
            for item in items {
                let path = SpaceAttributionEngine.normalizePath(item.standardizedFileURL.path)
                if item.pathExtension == "app" {
                    guard seenPaths.insert(path).inserted else { continue }
                    if let info = Bundle(url: item)?.infoDictionary,
                       let id = info["CFBundleIdentifier"] as? String {
                        let name = item.deletingPathExtension().lastPathComponent
                        found.append(InstalledApplication(bundleID: id, name: name, path: path))
                    }
                } else if depth < 1, (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    scanShallow(path, depth: depth + 1)
                }
            }
        }
        for root in searchRoots { scanShallow(root, depth: 0) }

        appDiscoveryLock.lock()
        cachedSystemApps = found
        appDiscoveryLock.unlock()
        return found
    }

    func isWrapperContainer(_ path: String) -> Bool {
        if rootSet.contains(path) { return true }
        if path == userLibrary || path == "/Library" { return true }
        let parent = SpaceAttributionEngine.parentPath(path)
        let name = SpaceAttributionEngine.lastComponent(path)
        if (parent == userLibrary || parent == "/Library") && Self.libraryBuckets.contains(name) {
            // Keep /Library/Developer as a single developerTool unit when it's system Library.
            if parent == "/Library" && name == "Developer" { return false }
            return true
        }
        if (parent == userLibrary + "/Application Support" ||
            parent == userLibrary + "/Caches" ||
            parent == "/Library/Application Support" ||
            parent == "/Library/Caches") && Self.vendorWrappers.contains(name) {
            return !(childrenByParent[path]?.isEmpty ?? true)
        }
        if parent == homePath && Self.projectContainers.contains(name) {
            return !(childrenByParent[path]?.isEmpty ?? true)
        }
        if parent == homePath && (name == ".cache" || name == ".local") {
            return !(childrenByParent[path]?.isEmpty ?? true)
        }
        if path == homePath + "/.local/share" {
            return !(childrenByParent[path]?.isEmpty ?? true)
        }
        return false
    }

    func classifyNode(_ path: String) -> SpaceOwnerMatch {
        let name = SpaceAttributionEngine.lastComponent(path)

        // 1. Trash
        if path == homePath + "/.Trash" {
            return SpaceOwnerMatch(
                id: "residue:trash",
                name: "废纸篓 (.Trash)",
                category: .residue,
                bundleID: nil,
                appBundlePath: nil,
                reason: "废纸篓待清空项目"
            )
        }

        // 2. Developer & AI tools
        if let dev = matchDeveloperTool(path) {
            return dev
        }

        // 3. Outer .app bundles
        if name.hasSuffix(".app") {
            if let app = snapshotAppsByPath[path] {
                return SpaceOwnerMatch(
                    id: "application:" + app.bundleID,
                    name: app.name,
                    category: .application,
                    bundleID: app.bundleID,
                    appBundlePath: path,
                    reason: "应用程序包"
                )
            }
            let appName = String(name.dropLast(4))
            return SpaceOwnerMatch(
                id: "application:bundle:" + path,
                name: appName,
                category: .application,
                bundleID: nil,
                appBundlePath: path,
                reason: "应用程序包"
            )
        }

        // 4. Desktop aliases (including ~/.vscode, ~/.cursor, ~/.claude, ~/.docker, LarkShell, Google/Chrome, etc.)
        let bucketInfo = libraryBucket(for: path)
        if let alias = matchDesktopAlias(path, folderName: name, bucket: bucketInfo?.bucket) {
            return alias
        }

        // 5. Library bucket resolution
        if let bucketInfo {
            let normalizedKey = stripGroupOrSuffix(bucketInfo.key, bucket: bucketInfo.bucket)

            // Exact bundle ID match
            if let app = snapshotAppsByID[normalizedKey] {
                return SpaceOwnerMatch(
                    id: "application:" + app.bundleID,
                    name: app.name,
                    category: .application,
                    bundleID: app.bundleID,
                    appBundlePath: app.path.isEmpty ? nil : app.path,
                    reason: "应用标识匹配 · \(bucketInfo.bucket)"
                )
            }

            // Bundle ID prefix match (e.g. com.tencent.workbuddy.mac.BundleMigration)
            if let prefixApp = allAppsSortedByBundleLen.first(where: { normalizedKey.hasPrefix($0.bundleID + ".") }) {
                let lower = normalizedKey.lowercased()
                if lower.contains("migration") || lower.contains("backup") {
                    return SpaceOwnerMatch(
                        id: "residue:" + path,
                        name: "\(prefixApp.name) 更新备份",
                        category: .residue,
                        bundleID: prefixApp.bundleID,
                        appBundlePath: prefixApp.path.isEmpty ? nil : prefixApp.path,
                        reason: "更新迁移备份 · \(bucketInfo.bucket)"
                    )
                }
                return SpaceOwnerMatch(
                    id: "application:" + prefixApp.bundleID,
                    name: prefixApp.name,
                    category: .application,
                    bundleID: prefixApp.bundleID,
                    appBundlePath: prefixApp.path.isEmpty ? nil : prefixApp.path,
                    reason: "辅助/更新缓存 · \(bucketInfo.bucket)"
                )
            }

            // Unique installed app name match
            if (bucketInfo.bucket == "Application Support" || bucketInfo.bucket == "Caches"),
               let matches = appsByName[name], matches.count == 1 {
                let app = matches[0]
                return SpaceOwnerMatch(
                    id: "application:" + app.bundleID,
                    name: app.name,
                    category: .application,
                    bundleID: app.bundleID,
                    appBundlePath: app.path.isEmpty ? nil : app.path,
                    reason: "同名目录匹配 · \(bucketInfo.bucket)"
                )
            }

            // Apple system components in Library
            if normalizedKey.hasPrefix("com.apple.") {
                let short = String(normalizedKey.dropFirst("com.apple.".count))
                return SpaceOwnerMatch(
                    id: "application:apple:" + normalizedKey,
                    name: "macOS · \(short)",
                    category: .application,
                    bundleID: normalizedKey,
                    appBundlePath: nil,
                    reason: "系统组件数据 · \(bucketInfo.bucket)"
                )
            }

            // Unmatched Library folders -> suspected residue / updater cache
            if Self.residueBuckets.contains(bucketInfo.bucket) {
                let lower = name.lowercased()
                let reason = (lower.contains("updater") || lower.contains("migration") || lower.contains("backup"))
                    ? "更新器或迁移备份缓存 · \(bucketInfo.bucket)"
                    : "未检测到对应已安装应用 · 疑似残留 (\(bucketInfo.bucket))"
                return SpaceOwnerMatch(
                    id: "residue:" + path,
                    name: name,
                    category: .residue,
                    bundleID: nil,
                    appBundlePath: nil,
                    reason: reason
                )
            }
        }

        // 6. Workspace & personal directories
        let parent = SpaceAttributionEngine.parentPath(path)
        let parentName = SpaceAttributionEngine.lastComponent(parent)
        let displayName = (parent.hasPrefix(homePath + "/") && Self.projectContainers.contains(parentName))
            ? parentName + "/" + name
            : name
        return SpaceOwnerMatch(
            id: "workspace:" + path,
            name: displayName,
            category: .workspace,
            bundleID: nil,
            appBundlePath: nil,
            reason: "个人或项目目录"
        )
    }

    private func resolveInstalledApp(forBundleIDs ids: [String], names: [String]) -> InstalledApplication? {
        for id in ids {
            if let app = snapshotAppsByID[id] { return app }
        }
        for name in names {
            if let matches = appsByName[name], let first = matches.first { return first }
        }
        return nil
    }

    private func matchDeveloperTool(_ path: String) -> SpaceOwnerMatch? {
        let rel: String? = path.hasPrefix(homePath + "/") ? String(path.dropFirst(homePath.count + 1)) : nil
        if path == "/Library/Developer" {
            return SpaceOwnerMatch(id: "tool:system-developer", name: "系统开发者工具 (/Library/Developer)", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "系统级开发工具链")
        }
        if path.hasPrefix("/private/var/folders/") || path.hasPrefix("/var/folders/") {
            let comp = SpaceAttributionEngine.lastComponent(path)
            if let app = snapshotAppsByID[comp] {
                return SpaceOwnerMatch(id: "application:" + app.bundleID, name: app.name, category: .application, bundleID: app.bundleID, appBundlePath: app.path.isEmpty ? nil : app.path, reason: "系统用户缓存 · /var/folders")
            }
            return SpaceOwnerMatch(id: "tool:darwin-user-cache", name: "macOS 用户临时与编译缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "用户级 /var/folders 缓存")
        }
        guard let rel else { return nil }
        switch rel {
        case "Library/Developer/Xcode", "Library/Caches/com.apple.dt.Xcode":
            return SpaceOwnerMatch(id: "tool:xcode", name: "Xcode 构建与设备支持", category: .developerTool, bundleID: "com.apple.dt.Xcode", appBundlePath: snapshotAppsByID["com.apple.dt.Xcode"]?.path, reason: "Xcode DerivedData / 设备支持")
        case "Library/Developer/CoreSimulator", "Library/Developer/XCTestDevices":
            return SpaceOwnerMatch(id: "tool:ios-simulators", name: "iOS / watchOS 模拟器", category: .developerTool, bundleID: "com.apple.dt.Xcode", appBundlePath: nil, reason: "Xcode 模拟器运行镜像")
        case "Library/Containers/com.apple.CoreDevice.CoreDeviceService":
            return SpaceOwnerMatch(id: "tool:apple-coredevice", name: "Apple CoreDevice 设备缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "真机调试符号与镜像缓存")
        case ".codex", "Library/Application Support/Codex", "Library/Caches/Codex":
            return SpaceOwnerMatch(id: "tool:codex", name: "Codex", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "AI 编程工具数据与缓存")
        case ".lmstudio", "Library/Application Support/LM Studio", "Library/Caches/LM Studio":
            return SpaceOwnerMatch(id: "tool:lmstudio", name: "LM Studio 与本地模型", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "本地大模型权重与数据")
        case ".ollama":
            return SpaceOwnerMatch(id: "tool:ollama", name: "Ollama 本地模型", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "本地大模型权重")
        case ".hermes":
            return SpaceOwnerMatch(id: "tool:hermes", name: "Hermes", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "AI 工具本地数据")
        case ".npm", "Library/Caches/npm":
            return SpaceOwnerMatch(id: "tool:npm", name: "npm 缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Node.js 包缓存")
        case "Library/pnpm", ".pnpm-store", "Library/Caches/pnpm":
            return SpaceOwnerMatch(id: "tool:pnpm", name: "pnpm 包存储", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "pnpm 全局内容寻址存储")
        case ".bun":
            return SpaceOwnerMatch(id: "tool:bun", name: "Bun 缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Bun 运行时与包缓存")
        case ".yarn", "Library/Caches/Yarn":
            return SpaceOwnerMatch(id: "tool:yarn", name: "Yarn 缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Yarn 包缓存")
        case "go", "Library/Caches/go-build":
            return SpaceOwnerMatch(id: "tool:go", name: "Go 工具链与构建缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Go 模块与编译缓存")
        case "Library/Android", ".android":
            return SpaceOwnerMatch(id: "tool:android", name: "Android SDK 与模拟器", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Android SDK / AVD 镜像")
        case ".gradle":
            return SpaceOwnerMatch(id: "tool:gradle", name: "Gradle 缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Gradle 依赖与构建缓存")
        case ".m2":
            return SpaceOwnerMatch(id: "tool:maven", name: "Maven 本地仓库", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Java 依赖仓库")
        case ".cocoapods", "Library/Caches/CocoaPods":
            return SpaceOwnerMatch(id: "tool:cocoapods", name: "CocoaPods 缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "iOS/macOS Pod 缓存")
        case ".cargo", ".rustup":
            return SpaceOwnerMatch(id: "tool:rust", name: "Rust (Cargo / Rustup)", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Rust 工具链与 Crate 缓存")
        case ".local/share/uv", "Library/Caches/uv", ".cache/uv", "Library/Caches/pip", ".cache/pip":
            return SpaceOwnerMatch(id: "tool:python-pkg", name: "Python (uv / pip) 缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Python 虚拟环境与包缓存")
        case ".cache/huggingface":
            return SpaceOwnerMatch(id: "tool:huggingface", name: "HuggingFace 模型缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "模型与数据集缓存")
        case "Library/Caches/ms-playwright":
            return SpaceOwnerMatch(id: "tool:playwright", name: "Playwright 浏览器缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "自动化测试浏览器内核")
        case "Library/Caches/Homebrew":
            return SpaceOwnerMatch(id: "tool:homebrew", name: "Homebrew 缓存", category: .developerTool, bundleID: nil, appBundlePath: nil, reason: "Homebrew 下载缓存")
        default:
            return nil
        }
    }

    private func matchDesktopAlias(_ path: String, folderName: String, bucket: String?) -> SpaceOwnerMatch? {
        let rel: String? = path.hasPrefix(homePath + "/") ? String(path.dropFirst(homePath.count + 1)) : nil
        let reasonSuffix = bucket.map { " · \($0)" } ?? ""

        func appMatch(
            canonicalID: String,
            fallbackName: String,
            candidateIDs: [String],
            candidateNames: [String],
            reason: String
        ) -> SpaceOwnerMatch {
            if let installed = resolveInstalledApp(forBundleIDs: candidateIDs, names: candidateNames) {
                return SpaceOwnerMatch(
                    id: "application:" + installed.bundleID,
                    name: installed.name,
                    category: .application,
                    bundleID: installed.bundleID,
                    appBundlePath: installed.path.isEmpty ? nil : installed.path,
                    reason: reason + reasonSuffix
                )
            }
            return SpaceOwnerMatch(
                id: "application:" + canonicalID,
                name: fallbackName,
                category: .application,
                bundleID: canonicalID,
                appBundlePath: nil,
                reason: reason + reasonSuffix
            )
        }

        if rel == ".vscode" || (bucket == "Application Support" && folderName == "Code") || (bucket == "Caches" && folderName == "Code") {
            return appMatch(canonicalID: "com.microsoft.VSCode", fallbackName: "Visual Studio Code", candidateIDs: ["com.microsoft.VSCode"], candidateNames: ["Visual Studio Code"], reason: "应用目录关联")
        }
        if rel == ".cursor" || (bucket == "Application Support" && folderName == "Cursor") || (bucket == "Caches" && folderName == "Cursor") {
            return appMatch(canonicalID: "com.todesktop.230313mzl4w4u92", fallbackName: "Cursor", candidateIDs: ["com.todesktop.230313mzl4w4u92"], candidateNames: ["Cursor"], reason: "应用目录关联")
        }
        if rel == ".claude" || (bucket == "Application Support" && (folderName == "Claude" || folderName == "Claude-3p")) {
            return appMatch(canonicalID: "com.anthropic.claudefordesktop", fallbackName: "Claude", candidateIDs: ["com.anthropic.claudefordesktop"], candidateNames: ["Claude"], reason: "应用目录关联")
        }
        if folderName == "LarkShell" || folderName == "com.bytedance.macos.feishu" || folderName == "com.electron.lark" {
            return appMatch(canonicalID: "com.bytedance.macos.feishu", fallbackName: "飞书 (Lark)", candidateIDs: ["com.electron.lark", "com.bytedance.macos.feishu", "com.electron.feishu"], candidateNames: ["Feishu", "Lark", "飞书"], reason: "飞书数据目录")
        }
        if path.hasSuffix("/Google/Chrome") {
            return appMatch(canonicalID: "com.google.Chrome", fallbackName: "Google Chrome", candidateIDs: ["com.google.Chrome"], candidateNames: ["Google Chrome"], reason: "二级厂商目录匹配")
        }
        if path.hasSuffix("/Google/Chrome Canary") {
            return appMatch(canonicalID: "com.google.Chrome.canary", fallbackName: "Google Chrome Canary", candidateIDs: ["com.google.Chrome.canary"], candidateNames: ["Google Chrome Canary"], reason: "二级厂商目录匹配")
        }
        if path.hasSuffix("/Microsoft/Edge") || folderName == "Microsoft Edge" {
            return appMatch(canonicalID: "com.microsoft.edgemac", fallbackName: "Microsoft Edge", candidateIDs: ["com.microsoft.edgemac"], candidateNames: ["Microsoft Edge"], reason: "二级厂商目录匹配")
        }
        if folderName == "com.tencent.xinWeChat" || folderName == "WeChat" {
            return appMatch(canonicalID: "com.tencent.xinWeChat", fallbackName: "微信 (WeChat)", candidateIDs: ["com.tencent.xinWeChat"], candidateNames: ["WeChat", "微信"], reason: "微信数据目录")
        }
        if folderName == "微信开发者工具" {
            return appMatch(canonicalID: "com.tencent.webplusdevtools", fallbackName: "微信开发者工具", candidateIDs: ["com.tencent.webplusdevtools"], candidateNames: ["wechatwebdevtools", "微信开发者工具"], reason: "应用目录关联")
        }
        if folderName == "dev.warp.Warp-Stable" || folderName == "Warp" {
            return appMatch(canonicalID: "dev.warp.Warp-Stable", fallbackName: "Warp", candidateIDs: ["dev.warp.Warp-Stable"], candidateNames: ["Warp"], reason: "应用目录关联")
        }
        if folderName == "CherryStudio" {
            return appMatch(canonicalID: "com.kangfenmao.CherryStudio", fallbackName: "Cherry Studio", candidateIDs: ["com.kangfenmao.CherryStudio"], candidateNames: ["Cherry Studio"], reason: "应用目录关联")
        }
        if folderName == "alma" {
            return appMatch(canonicalID: "com.alma.app", fallbackName: "Alma", candidateIDs: ["com.alma.app"], candidateNames: ["Alma"], reason: "应用目录关联")
        }
        if rel == ".docker" || folderName == "com.docker.docker" || folderName == "group.com.docker" {
            return appMatch(canonicalID: "com.docker.docker", fallbackName: "Docker", candidateIDs: ["com.docker.docker"], candidateNames: ["Docker"], reason: "容器运行数据")
        }
        if rel == ".orbstack" || folderName.hasSuffix(".dev.orbstack") || folderName == "dev.orbstack.OrbStack" {
            return appMatch(canonicalID: "dev.orbstack.OrbStack", fallbackName: "OrbStack", candidateIDs: ["dev.orbstack.OrbStack"], candidateNames: ["OrbStack"], reason: "容器运行数据")
        }
        return nil
    }

    private func libraryBucket(for path: String) -> (bucket: String, key: String, isDirect: Bool)? {
        for lib in [userLibrary, "/Library"] {
            let prefix = lib + "/"
            guard path.hasPrefix(prefix) else { continue }
            let rest = String(path.dropFirst(prefix.count))
            let parts = rest.split(separator: "/", maxSplits: 3, omittingEmptySubsequences: true).map(String.init)
            guard parts.count >= 2, Self.libraryBuckets.contains(parts[0]) else { continue }
            if parts.count == 2 {
                return (parts[0], parts[1], true)
            }
            if parts.count == 3, Self.vendorWrappers.contains(parts[1]),
               (parts[0] == "Application Support" || parts[0] == "Caches") {
                return (parts[0], parts[1] + "/" + parts[2], false)
            }
        }
        return nil
    }

    private func stripGroupOrSuffix(_ rawKey: String, bucket: String) -> String {
        var key = rawKey
        if bucket == "Preferences", key.hasSuffix(".plist") {
            key = String(key.dropLast(6))
        } else if bucket == "Saved Application State", key.hasSuffix(".savedState") {
            key = String(key.dropLast(11))
        } else if bucket == "Group Containers" {
            if key.hasPrefix("group.") {
                key = String(key.dropFirst(6))
            } else if let dot = key.firstIndex(of: "."), key.distance(from: key.startIndex, to: dot) == 10 {
                // Strip 10-character Apple Team ID prefix like "UBF8T346G9.Office".
                key = String(key[key.index(after: dot)...])
            }
        }
        return key
    }
}
