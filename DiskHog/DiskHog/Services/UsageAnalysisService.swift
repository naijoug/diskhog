import Foundation
import Darwin

struct InstalledApplication: Sendable {
    let bundleID: String
    let name: String
    let path: String
}

/// Attribution only consumes disjoint subtrees; directory rows are a separate, hierarchical view.
struct UsageAnalysisService {
    static let version = 1
    static let derivedDataSuffix = "/Library/Developer/Xcode/DerivedData"

    /// Best-effort metadata only. Never follow links inside DerivedData or open the workspace.
    private static func workspacePath(in directory: String, relativeTo root: Int32) -> String? {
        struct Info: Decodable {
            let WorkspacePath: String
        }
        let fd = openat(root, directory + "/info.plist", O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW_ANY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var metadata = stat()
        guard fstat(fd, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFREG,
              (1...65536).contains(metadata.st_size) else { return nil }
        let length = Int(metadata.st_size)
        var data = Data(count: length)
        let count = data.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, length) }
        guard count == length,
              let path = try? PropertyListDecoder().decode(Info.self, from: data).WorkspacePath,
              path.hasPrefix("/"), path != "/", !path.contains("\0") else { return nil }
        return path
    }

    static func analyze(items: [DiskItem], applications: [InstalledApplication], home: URL,
                        scope: [String], volumeID: String, startedAt: Date, metric: String = "logical-bytes-v1-depth5") -> UsageAnalysis {
        var entries: [UsageEntry] = []
        var workspaces: [String: String] = [:]
        let derivedData = home.standardizedFileURL.path + derivedDataSuffix
        var appLocations: [String: [UsageEntry.Location]] = [:]
        let byID = Dictionary(applications.map { ($0.bundleID, $0) }, uniquingKeysWith: { a, _ in a })
        let byPath = Dictionary(applications.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        let byName = Dictionary(grouping: applications, by: { $0.name })
        let libraryRoots = [home.appendingPathComponent("Library").standardizedFileURL.path, "/Library"]

        func owner(_ item: DiskItem) -> (InstalledApplication, String)? {
            let path = item.path.standardizedFileURL.path
            if let app = byPath[path] { return (app, "应用程序包") }
            for library in libraryRoots {
                for folder in ["Application Support", "Caches", "Containers", "Logs", "Preferences", "Saved Application State"] {
                    let parent = library + "/" + folder
                    guard item.path.deletingLastPathComponent().standardizedFileURL.path == parent else { continue }
                    var key = item.name
                    if folder == "Preferences", key.hasSuffix(".plist") { key = String(key.dropLast(6)) }
                    if folder == "Saved Application State", key.hasSuffix(".savedState") { key = String(key.dropLast(11)) }
                    if let app = byID[key] { return (app, "应用标识匹配 · \(folder)") }
                    if folder == "Application Support", let matches = byName[key], matches.count == 1 {
                        return (matches[0], "同名目录匹配 · 可在 Finder 核对")
                    }
                }
            }
            return nil
        }
        func directories(_ item: DiskItem) {
            if item.isDirectory {
                let path = item.path.standardizedFileURL.path
                if path == derivedData {
                    let root = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
                    if root >= 0 {
                        defer { close(root) }
                        for child in item.children ?? [] where child.isDirectory {
                            if Task.isCancelled { break }
                            let childPath = child.path.standardizedFileURL.path
                            workspaces[childPath] = workspacePath(in: child.path.lastPathComponent, relativeTo: root)
                        }
                    }
                }
                entries.append(UsageEntry(id: "directory:" + path, name: item.name, kind: .directory,
                                          size: item.size, locations: [.init(path: path, size: item.size, reason: "目录汇总")]))
            }
            for child in item.children ?? [] { directories(child) }
        }
        func attribute(_ item: DiskItem) {
            if let (app, reason) = owner(item) {
                appLocations[app.bundleID, default: []].append(.init(path: item.path.standardizedFileURL.path, size: item.size, reason: reason))
                return
            }
            for child in item.children ?? [] { attribute(child) }
        }
        for item in items { directories(item); attribute(item) }
        for (id, locations) in appLocations {
            entries.append(UsageEntry(id: "application:" + id, name: byID[id]?.name ?? id, kind: .application,
                                      size: locations.reduce(0) { $0 + $1.size }, locations: locations.sorted { $0.path < $1.path }))
        }
        return UsageAnalysis(version: version, volumeID: volumeID, scope: scope.sorted(), metric: metric,
                             startedAt: startedAt, entries: entries.sorted { $0.id < $1.id },
                             derivedDataWorkspaces: workspaces)
    }

    static func discoverApplications(in items: [DiskItem]) -> [InstalledApplication] {
        var result: [InstalledApplication] = []
        func visit(_ item: DiskItem) {
            if item.isDirectory, item.path.pathExtension == "app" {
                if let info = Bundle(url: item.path)?.infoDictionary,
                   let id = info["CFBundleIdentifier"] as? String {
                    result.append(InstalledApplication(bundleID: id, name: item.path.deletingPathExtension().lastPathComponent,
                                                       path: item.path.standardizedFileURL.path))
                }
                return // Embedded helpers belong to the outer application.
            }
            for child in item.children ?? [] { visit(child) }
        }
        items.forEach(visit)
        return result
    }
}

struct UsageCapture {
    let snapshot: DiskSnapshot
}

enum ScanRootStatus: Equatable {
    case pending, scanning, completed, cancelled
    case partial(skippedPaths: [String])
    case failed(message: String)
}

struct ScanRootDiagnostic: Equatable {
    let path: String
    var status: ScanRootStatus = .pending
}

enum ScanPhase: String {
    case scanning = "扫描目录"
    case readingCapacity = "读取磁盘容量"
    case analyzing = "分析磁盘用量"
    case verifyingPermission = "复核磁盘权限"
    case checkingBaseline = "复核每日基准"
    case saving = "保存记录"
    case cleanup = "清理旧记录"
    case saved = "记录已保存"
    case cancelled = "扫描已取消"
    case crossedDay = "扫描已跨日"
}

struct ScanDiagnostics: Equatable {
    let taskID: UUID
    let startedAt: Date
    let source: DiskSnapshot.Source
    var phase: ScanPhase
    var roots: [ScanRootDiagnostic]
}

enum UsageCaptureEvent {
    case started(paths: [String])
    case root(index: Int, status: ScanRootStatus)
    case readingCapacity, analyzing
}

@MainActor
final class UsageCaptureService {
    let scanner: any DiskScanning
    let home: URL
    private let explicitRoots: [URL]?
    var includesSharedLibrary: Bool
    var includesUserCaches: Bool
    var roots: [URL] {
        if let explicitRoots { return explicitRoots }
        // Scan smaller and opt-in roots before the large home directory so unrecoverable
        // permission errors fail fast instead of discarding minutes of home-directory work.
        var result: [URL] = []
        if includesUserCaches {
            result.append(contentsOf: Self.darwinUserCacheRoots())
        }
        if includesSharedLibrary {
            result.append(URL(fileURLWithPath: "/Library"))
        }
        result.append(URL(fileURLWithPath: "/Applications"))
        result.append(home)
        return result
    }
    private let now: () -> Date
    private let readCapacity: (URL) async throws -> VolumeCapacity

    static func darwinUserCacheRoots() -> [URL] {
        let keys = [_CS_DARWIN_USER_CACHE_DIR, _CS_DARWIN_USER_TEMP_DIR]
        var seen: Set<String> = []
        var urls: [URL] = []
        let fm = FileManager.default
        for key in keys {
            let length = Darwin.confstr(key, nil, 0)
            guard length > 1 else { continue }
            var buffer = [CChar](repeating: 0, count: length)
            guard Darwin.confstr(key, &buffer, length) > 0 else { continue }
            let rawPath = String(cString: buffer)
            let url = URL(fileURLWithPath: rawPath).standardizedFileURL.resolvingSymlinksInPath()
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue, seen.insert(url.path).inserted {
                urls.append(url)
            }
        }
        return urls
    }

    init(
        scanner: any DiskScanning,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        roots: [URL]? = nil,
        includesSharedLibrary: Bool = false,
        includesUserCaches: Bool = false,
        readCapacity: @escaping (URL) async throws -> VolumeCapacity = VolumeCapacity.read(at:),
        now: @escaping () -> Date = Date.init
    ) {
        self.readCapacity = readCapacity
        self.now = now
        self.scanner = scanner
        self.home = home.standardizedFileURL.resolvingSymlinksInPath()
        self.includesSharedLibrary = includesSharedLibrary
        self.includesUserCaches = includesUserCaches
        self.explicitRoots = roots?.map { $0.standardizedFileURL.resolvingSymlinksInPath() }
    }

    func capture(startedAt: Date, progress: (UsageCaptureEvent) -> Void) async throws -> UsageCapture {
        func emit(_ event: UsageCaptureEvent) throws {
            try Task.checkCancellation()
            progress(event)
            try Task.checkCancellation()
        }

        let roots = self.roots // Freeze scope for the entire capture.
        let paths = roots.map { $0.standardizedFileURL.path }
        try emit(.started(paths: paths))
        let scope = paths.sorted()
        var items: [DiskItem] = []
        for (index, root) in roots.enumerated() {
            try emit(.root(index: index, status: .scanning))
            let report: DiskScanReport
            do {
                report = try await scanner.scanDirectoryWithReport(
                    at: root,
                    maxDepth: 5,
                    hotspotMaxDepth: 8,
                    hotspotMinSize: 20 * 1024 * 1024,
                    includeFiles: false,
                    useCache: false
                )
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try emit(.root(index: index, status: .failed(message: error.localizedDescription)))
                throw error
            }
            guard report.isComplete else {
                try emit(.root(index: index, status: .partial(skippedPaths: report.skippedPaths)))
                throw DiskHogError.scanFailed(reason: "\(root.path) 有 \(report.skippedPaths.count) 项无法读取，本次记录未保存")
            }
            items.append(report.item)
            try emit(.root(index: index, status: .completed))
        }
        try emit(.readingCapacity)
        let capacity: VolumeCapacity
        do {
            capacity = try await readCapacity(home)
        } catch {
            try Task.checkCancellation()
            throw error
        }
        try emit(.analyzing)
        let topItems = Array(items.sorted { $0.size > $1.size }.prefix(20)).map { item in
            var summary = item
            summary.children = nil
            return summary
        }
        let capturedItems = items
        items.removeAll(keepingCapacity: false)
        let volumeID = capacity.volumeID
        let capturedHome = home
        let metric = scanner.measurement == .allocated ? "allocated-bytes-v3-depth5-same-device" : "logical-bytes-v3-depth5-same-device"
        let task = Task.detached(priority: .utility) {
            try Task.checkCancellation()
            let analysis: UsageAnalysis = autoreleasepool {
                let applications = UsageAnalysisService.discoverApplications(in: capturedItems)
                return UsageAnalysisService.analyze(
                    items: capturedItems,
                    applications: applications,
                    home: capturedHome,
                    scope: scope,
                    volumeID: volumeID,
                    startedAt: startedAt,
                    metric: metric
                )
            }
            try Task.checkCancellation()
            return analysis
        }
        let analysis = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        try Task.checkCancellation()
        return UsageCapture(snapshot: DiskSnapshot(date: now(), totalSize: capacity.total, availableSize: capacity.free,
                                                   topItems: topItems, analysis: analysis,
                                                   availableForImportantUsage: capacity.important))
    }
}
