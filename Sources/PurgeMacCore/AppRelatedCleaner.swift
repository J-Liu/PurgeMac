// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import Foundation

/// A single related item that could not be moved to the Trash.
public struct AppRelatedFailure {
    /// The path that failed to move.
    public let path: String
    /// A human-readable description of why the move failed.
    public let reason: String

    public init(path: String, reason: String) {
        self.path = path
        self.reason = reason
    }
}

/// The outcome of an app-related cleanup run.
public struct AppRelatedCleanResult {
    /// Items that were successfully moved to the Trash.
    public let succeeded: [AppRelatedItem]
    /// Items that could not be moved.
    public let failures: [AppRelatedFailure]
    /// Total bytes released by the successfully removed items.
    public let freedBytes: Int64

    public init(succeeded: [AppRelatedItem], failures: [AppRelatedFailure], freedBytes: Int64) {
        self.succeeded = succeeded
        self.failures = failures
        self.freedBytes = freedBytes
    }
}

/// Moves user-selected app-related items to the Trash.
public final class AppRelatedCleaner {
    public init() {}

    /// Moves each given item to the Trash, reporting successes and failures.
    public func clean(_ items: [AppRelatedItem]) -> AppRelatedCleanResult {
        var succeeded: [AppRelatedItem] = []
        var failures: [AppRelatedFailure] = []
        var freedBytes: Int64 = 0
        let fileManager = FileManager.default

        LogSettings.write(category: "AppRelatedCleaner", "Starting clean: \(items.count) items")

        for item in items {
            let url = URL(fileURLWithPath: item.path)
            LogSettings.write(category: "AppRelatedCleaner", "Attempting to move: \(item.path)")
            
            do {
                _ = try fileManager.trashItem(at: url, resultingItemURL: nil)
                LogSettings.write(category: "AppRelatedCleaner", "SUCCESS: \(item.path)")
                succeeded.append(item)
                freedBytes += item.size
            } catch {
                let nsError = error as NSError
                LogSettings.write(category: "AppRelatedCleaner", "FAILED: \(item.path)")
                LogSettings.write(category: "AppRelatedCleaner", "  Error domain: \(nsError.domain)")
                LogSettings.write(category: "AppRelatedCleaner", "  Error code: \(nsError.code)")
                LogSettings.write(category: "AppRelatedCleaner", "  Error description: \(error.localizedDescription)")
                
                failures.append(AppRelatedFailure(path: item.path, reason: error.localizedDescription))
            }
        }

        LogSettings.write(category: "AppRelatedCleaner", "Clean complete: \(succeeded.count) succeeded, \(failures.count) failed")
        return AppRelatedCleanResult(succeeded: succeeded, failures: failures, freedBytes: freedBytes)
    }

    /// Moves items to Trash using administrator privileges via osascript.
    public func cleanWithAdminPrivileges(_ items: [AppRelatedItem]) -> AppRelatedCleanResult {
        var succeeded: [AppRelatedItem] = []
        var failures: [AppRelatedFailure] = []
        var freedBytes: Int64 = 0

        LogSettings.write(category: "AppRelatedCleaner", "Starting admin clean: \(items.count) items")

        for item in items {
            let escapedPath = item.path.replacingOccurrences(of: "'", with: "'\\''")
            // Move to Trash by moving to ~/.Trash directory
            let trashPath = NSString(string: "~/.Trash").expandingTildeInPath
            let itemName = URL(fileURLWithPath: item.path).lastPathComponent
            let destPath = trashPath + "/" + itemName
            let escapedDest = destPath.replacingOccurrences(of: "'", with: "'\\''")
            
            // Clear flags and xattrs, then move to Trash
            let script = "do shell script \"chflags -R nouchg,noschg '\(escapedPath)' 2>/dev/null; xattr -cr '\(escapedPath)' 2>/dev/null; mv '\(escapedPath)' '\(escapedDest)' 2>&1\" with administrator privileges"

            LogSettings.write(category: "AppRelatedCleaner", "Attempting admin move to trash: \(item.path)")

            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            task.arguments = ["-e", script]
            let pipe = Pipe()
            task.standardError = pipe

            do {
                try task.run()
                task.waitUntilExit()

                if task.terminationStatus == 0 {
                    LogSettings.write(category: "AppRelatedCleaner", "SUCCESS (admin): \(item.path)")
                    succeeded.append(item)
                    freedBytes += item.size
                } else {
                    let errorData = pipe.fileHandleForReading.readDataToEndOfFile()
                    let errorMessage = String(data: errorData, encoding: .utf8) ?? "Unknown error"
                    
                    LogSettings.write(category: "AppRelatedCleaner", "FAILED (admin): \(item.path)")
                    LogSettings.write(category: "AppRelatedCleaner", "  Error: \(errorMessage)")

                    // Check for protected container error
                    let isProtectedContainer = errorMessage.contains("containermanagerd.metadata.plist") ||
                                                (errorMessage.contains("Operation not permitted") &&
                                                 item.path.contains("/Containers/"))

                    let reason: String
                    if isProtectedContainer {
                        reason = "Protected by macOS SIP. Restart in Recovery Mode (Cmd+R) to delete this container."
                    } else {
                        reason = errorMessage.isEmpty ? "Command failed with exit code \(task.terminationStatus)" : errorMessage
                    }

                    failures.append(AppRelatedFailure(path: item.path, reason: reason))
                }
            } catch {
                LogSettings.write(category: "AppRelatedCleaner", "FAILED (admin): \(item.path) - \(error.localizedDescription)")
                failures.append(AppRelatedFailure(path: item.path, reason: error.localizedDescription))
            }
        }

        LogSettings.write(category: "AppRelatedCleaner", "Admin clean complete: \(succeeded.count) succeeded, \(failures.count) failed")
        return AppRelatedCleanResult(succeeded: succeeded, failures: failures, freedBytes: freedBytes)
    }
}