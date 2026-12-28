// The app's own run log, in two layers (GOALS, Run logging): fdb-app.log beside auto.log, timestamped,
// capped at 5,000 lines, mode 0o600, secrets redacted at write time; and the built-in os.log Logger
// mirroring run events with dynamic content private by default. The app never writes auto.log.

import Foundation
import OSLog

enum AppLog {
    static let maxLines = 5000

    private static let logger = Logger(subsystem: "dev.databrokers.fdb-app", category: "runs")

    static func logRun(_ arguments: [String], status: Int32) {
        logger.info("Run \(arguments.joined(separator: " "), privacy: .private) finished with status \(status, privacy: .private)")
    }

    /// Replace every non-empty secret value in a line with "[redacted]".
    static func redact(_ line: String, secrets: [String]) -> String {
        var result = line
        for secret in secrets where !secret.isEmpty {
            result = result.replacingOccurrences(of: secret, with: "[redacted]")
        }
        return result
    }

    static func cappedLines(existing: [String], new: [String], limit: Int = maxLines) -> [String] {
        let combined = existing + new
        return combined.count > limit ? Array(combined.suffix(limit)) : combined
    }

    /// Append one timestamped, redacted line to fdb-app.log, returning the stamped line.
    /// A failure to write never stops a run.
    @discardableResult
    static func append(_ line: String, to path: String, secrets: [String] = []) -> String {
        let stamped = ISO8601DateFormatter().string(from: Date()) + " " + redact(line, secrets: secrets)
        let manager = FileManager.default
        let parent = (path as NSString).deletingLastPathComponent
        if !manager.fileExists(atPath: parent) {
            try? manager.createDirectory(atPath: parent, withIntermediateDirectories: true,
                                         attributes: [.posixPermissions: 0o700])
        }
        var lines: [String] = []
        if let data = manager.contents(atPath: path), let text = String(data: data, encoding: .utf8) {
            lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        }
        let updated = cappedLines(existing: lines, new: [stamped])
        do {
            try (updated.joined(separator: "\n") + "\n").write(toFile: path, atomically: true, encoding: .utf8)
            try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        } catch {
            // The in-memory log still shows the run; the file layer is best-effort.
        }
        return stamped
    }

    /// The last `limit` lines of a file, as written. Read-only; scheduled runs are never parsed.
    static func readTail(_ path: String, limit: Int = 200) -> [String] {
        guard let data = FileManager.default.contents(atPath: path),
              let text = String(data: data, encoding: .utf8) else { return [] }
        return Array(text.split(separator: "\n", omittingEmptySubsequences: true).suffix(limit).map(String.init))
    }
}
