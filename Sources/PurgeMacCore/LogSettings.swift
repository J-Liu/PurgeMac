// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import Foundation

/// Manages log settings for the app.
public final class LogSettings {
    public static let shared = LogSettings()

    private init() {}

    // MARK: - App Log

    public var logEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "app.log.enabled") }
        set { UserDefaults.standard.set(newValue, forKey: "app.log.enabled") }
    }

    public var logPath: String {
        get {
            let defaultPath = "~/Library/Application Support/PurgeMac/purgemac.log"
            if let saved = UserDefaults.standard.string(forKey: "app.log.path"), !saved.isEmpty {
                return saved
            }
            return defaultPath
        }
        set { UserDefaults.standard.set(newValue, forKey: "app.log.path") }
    }
    
    /// Returns the expanded absolute path for writing.
    public var expandedLogPath: String {
        NSString(string: logPath).expandingTildeInPath
    }

    // MARK: - Helper

    /// Write log to file.
    public static func write(_ message: String) {
        guard shared.logEnabled else { return }
        let path = shared.expandedLogPath
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(timestamp)] \(message)\n"
        let url = URL(fileURLWithPath: path)

        // Ensure directory exists
        let directory = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(line.data(using: .utf8)!)
            handle.closeFile()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// Write log with category prefix.
    public static func write(category: String, _ message: String) {
        write("[\(category)] \(message)")
    }

    /// Clear log file.
    public static func clearLog() {
        let path = shared.expandedLogPath
        let url = URL(fileURLWithPath: path)
        
        // Check if file exists
        guard FileManager.default.fileExists(atPath: path) else { return }
        
        // Truncate the file (clear content) instead of deleting
        try? "".write(to: url, atomically: true, encoding: .utf8)
    }

    /// Get log file size.
    public static func logFileSize() -> Int64 {
        let path = shared.expandedLogPath
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attributes[.size] as? Int64 else {
            return 0
        }
        return size
    }
}