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
            let defaultPath = NSHomeDirectory() + "/Library/Application Support/PurgeMac/purgemac.log"
            return UserDefaults.standard.string(forKey: "app.log.path") ?? defaultPath
        }
        set { UserDefaults.standard.set(newValue, forKey: "app.log.path") }
    }

    // MARK: - Helper

    /// Write log to file.
    public static func write(_ message: String) {
        guard shared.logEnabled else { return }
        let path = shared.logPath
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
        let path = shared.logPath
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.removeItem(at: url)
    }

    /// Get log file size.
    public static func logFileSize() -> Int64 {
        let path = shared.logPath
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attributes[.size] as? Int64 else {
            return 0
        }
        return size
    }
}