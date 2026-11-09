import AppKit
import Foundation

let command = CommandLine.arguments[1]
if command == "pids" || command == "stop" {
    let path = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL.path
    let apps = NSWorkspace.shared.runningApplications.filter {
        $0.bundleURL?.standardizedFileURL.path == path
    }
    if command == "stop" { for app in apps { app.terminate() } }
    else { print(apps.map { String($0.processIdentifier) }.joined(separator: ",")) }
} else if command == "history" {
    let expected = UUID(uuidString: CommandLine.arguments[2])!
    let snapshots = try StorageService().loadSnapshots()
    guard let fixture = snapshots.first(where: { $0.id == expected }),
          fixture.totalSize == 123456789, fixture.availableSize == 987654321 else {
        fatalError("Upgrade history fixture did not reload correctly")
    }
    print("HISTORY_RELOADED: \(expected.uuidString)")
}
