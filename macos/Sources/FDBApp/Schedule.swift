// The Mac's own schedule, written by the app itself: a LaunchAgent plist
// that launchd runs as the user, at a set time or every N hours. The CLI
// has no schedule command — `auto` is the engine, this is only its
// launchd wiring. Raw plist facts are read back by ScheduleFacts.

import Foundation

@MainActor
enum Schedule {
    nonisolated static let label = "dev.databrokers.fdb-auto"

    /// The extra `auto` arguments for a run: --limit always, clamped to
    /// 0...200 (D7), then --send and --inbox when on.
    nonisolated static func extraArguments(send: Bool, inbox: Bool, limit: Int) -> [String] {
        var extra = ["--limit", String(min(max(limit, 0), 200))]
        if send { extra.append("--send") }
        if inbox { extra.append("--inbox") }
        return extra
    }

    /// HH:MM in 24-hour time, or nil when it is not one.
    nonisolated static func parseAt(_ value: String) -> (hour: Int, minute: Int)? {
        let parts = value.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return (hour, minute)
    }

    nonisolated static func buildPlist(programArguments: [String], at: String, everyHours: Int, logPath: String) -> [String: Any] {
        var plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": programArguments,
            "RunAtLoad": false,
            "StandardOutPath": logPath,
            "StandardErrorPath": logPath,
            "ProcessType": "Background",
        ]
        if everyHours > 0 {
            plist["StartInterval"] = everyHours * 3600
        } else if let parsed = parseAt(at) {
            plist["StartCalendarInterval"] = ["Hour": parsed.hour, "Minute": parsed.minute]
        }
        return plist
    }

    private static var guiDomain: String { "gui/\(getuid())" }

    private static func launchctl(_ arguments: [String], check: Bool = false) -> (status: Int32, out: String, err: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        do { try process.run() } catch {
            return (-1, "", "Could not start launchctl: \(error.localizedDescription)")
        }
        process.waitUntilExit()
        let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (process.terminationStatus, out, err)
    }

    private static func launchctlError(_ result: (status: Int32, out: String, err: String)) -> String {
        "launchctl said: \(result.err.isEmpty ? result.out : result.err)"
    }

    static func install(config: Config, at: String, everyHours: Int, send: Bool, inbox: Bool, limit: Int) -> String {
        if everyHours > 0 {
            guard (1...720).contains(everyHours) else {
                return "Give the interval as a whole number of hours between 1 and 720."
            }
        } else if parseAt(at) == nil {
            return "Give the time as HH:MM in 24-hour time, such as 09:00."
        }
        let folder = (NSHomeDirectory() as NSString).expandingTildeInPath + "/Library/LaunchAgents"
        do {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        } catch {
            return "Could not create \(folder): \(error.localizedDescription)"
        }
        let arguments = config.program + ["auto"]
            + extraArguments(send: send, inbox: inbox, limit: limit)
        let plist = buildPlist(programArguments: arguments, at: at, everyHours: everyHours, logPath: config.autoLogFile)
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: URL(fileURLWithPath: config.plistFile), options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: config.plistFile)
        } catch {
            return "Could not write the schedule at \(config.plistFile): \(error.localizedDescription)"
        }
        _ = launchctl(["bootout", "\(guiDomain)/\(label)"])  // an old copy, if loaded, gives way to the new one
        let loaded = launchctl(["bootstrap", guiDomain, config.plistFile])
        guard loaded.status == 0 else { return launchctlError(loaded) }
        return "Installed the schedule at \(config.plistFile). Runs \"auto\" \(everyHours > 0 ? "every \(everyHours) hour(s)" : "daily at \(at)")"
            + (send ? " --send" : "") + (inbox ? " --inbox" : "") + " and its words go to \(config.autoLogFile)."
            + (send ? " For a scheduled run to sign in, set Remember on the Mailbox screen so the app password goes to the Keychain."
                    : "")
    }

    static func remove(config: Config) -> String {
        _ = launchctl(["bootout", "\(guiDomain)/\(label)"])  // not loaded: nothing to take down
        try? FileManager.default.removeItem(atPath: config.plistFile)
        return "The schedule is taken down. Nothing runs on its own now; \"auto\" still works whenever you run it."
    }

    static func runNow(config: Config) -> String {
        guard ScheduleFacts.installed(atPath: config.plistFile) else {
            return "Nothing is scheduled yet. Install a schedule first."
        }
        let started = launchctl(["kickstart", "--k", "\(guiDomain)/\(label)"])
        guard started.status == 0 else { return launchctlError(started) }
        return "Started a run now. Its words go to \(config.autoLogFile); check with Status."
    }

    static func status(config: Config) -> String {
        guard ScheduleFacts.installed(atPath: config.plistFile) else {
            return "Nothing is scheduled. Install one to put \"auto --send --inbox\" on the Mac's own schedule."
        }
        var lines: [String] = []
        if let data = FileManager.default.contents(atPath: config.plistFile),
           let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
            let programArgs = (plist["ProgramArguments"] as? [String]) ?? []
            lines.append("The schedule is installed at \(config.plistFile). It runs: \(programArgs.dropFirst(2).joined(separator: " "))")
            if let interval = plist["StartInterval"] as? Double, interval > 0 {
                lines.append("  every \(Int(interval / 3600)) hour(s)")
            } else if let calendar = plist["StartCalendarInterval"] as? [String: Any] {
                lines.append("  daily at \(String(format: "%02d:%02d", calendar["Hour"] as? Int ?? 0, calendar["Minute"] as? Int ?? 0))")
            }
        } else {
            lines.append("The schedule is installed at \(config.plistFile), but it cannot be read. Install it again.")
        }
        let printed = launchctl(["print", "\(guiDomain)/\(label)"])
        if printed.status != 0 {
            lines.append("launchd does not have it loaded right now. Install it again to load it.")
        } else {
            for key in ["state", "last exit code", "runs"] {
                if let range = printed.out.range(of: "\(key) = ", options: .regularExpression) {
                    let rest = printed.out[range.upperBound...]
                    lines.append("  \(key): \(rest.prefix(while: { $0 != "\n" }))")
                }
            }
        }
        let tail = AppLog.readTail(config.autoLogFile, limit: 5)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if tail.isEmpty {
            lines.append("No run has written to \(config.autoLogFile) yet.")
        } else {
            lines.append("The last words of \(config.autoLogFile):")
            lines += tail.map { "  \($0)" }
        }
        return lines.joined(separator: "\n")
    }
}
