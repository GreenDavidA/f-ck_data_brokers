// Raw LaunchAgent-plist facts only, read the way schedule.status() reads them: installed?, daily HH:MM or
// every N hours, and the auto flags the plist carries. launchd state (loaded?, last exit code) is not
// re-derived here — the Schedule screen shows the CLI's own `schedule status` words for that.

import Foundation

struct ScheduleFacts: Equatable {
    var dailyAt: String?    // "HH:MM", when StartCalendarInterval is present
    var everyHours: Int?    // when StartInterval is present
    var send = false
    var inbox = false
    var limit: Int?

    static func parse(_ data: Data) -> ScheduleFacts? {
        var format: PropertyListSerialization.PropertyListFormat = .binary
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: &format),
              let plist = object as? [String: Any] else { return nil }
        var facts = ScheduleFacts()
        if let interval = plist["StartInterval"] as? Double, interval > 0 {
            facts.everyHours = Int(interval / 3600)
        } else if let calendar = plist["StartCalendarInterval"] as? [String: Any] {
            let hour = calendar["Hour"] as? Int ?? 0
            let minute = calendar["Minute"] as? Int ?? 0
            facts.dailyAt = String(format: "%02d:%02d", hour, minute)
        }
        let programArgs = plist["ProgramArguments"] as? [String] ?? []
        facts.send = programArgs.contains("--send")
        facts.inbox = programArgs.contains("--inbox")
        if let index = programArgs.firstIndex(of: "--limit"), index + 1 < programArgs.count {
            facts.limit = Int(programArgs[index + 1])
        }
        return facts
    }

    /// Nil when the plist is absent or cannot be parsed; `installed(atPath:)` says which.
    static func load(fromPath path: String) -> ScheduleFacts? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return parse(data)
    }

    static func installed(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    /// The Schedule screen's install argument list (D7): --limit is always passed, clamped to 0...200.
    static func installArguments(at: String, every: Int, send: Bool, inbox: Bool, limit: Int) -> [String] {
        var arguments = ["schedule", "install"]
        if every > 0 { arguments += ["--every", String(every)] } else { arguments += ["--at", at] }
        if send { arguments.append("--send") }
        if inbox { arguments.append("--inbox") }
        arguments += ["--limit", String(min(max(limit, 0), 200))]
        return arguments
    }
}
