// Running the tool: the same commands a person types, as subprocesses, with their words coming back.
// Nothing is reimplemented here — the CLI is the workflow, and this is its hands. Runs are recorded in the
// app's own fdb-app.log (AppLog), never in the tool's auto.log.

import Foundation
import Combine

@MainActor
final class Config: ObservableObject {
    @Published var repoPath: String { didSet { UserDefaults.standard.set(repoPath, forKey: "fdb.repoPath") } }
    @Published var pythonPath: String { didSet { UserDefaults.standard.set(pythonPath, forKey: "fdb.pythonPath") } }
    @Published var fdbHome: String { didSet { UserDefaults.standard.set(fdbHome, forKey: "fdb.fdbHome") } }
    @Published var showWalkthrough: Bool { didSet { UserDefaults.standard.set(showWalkthrough, forKey: "fdb.showWalkthrough") } }
    @Published var walkthroughDismissed: Bool { didSet { UserDefaults.standard.set(walkthroughDismissed, forKey: "fdb.walkthroughDismissed") } }
    /// The first-run agent splash has played once (app-side, like the CLI's intro-seen stamp).
    @Published var introSeen: Bool { didSet { UserDefaults.standard.set(introSeen, forKey: "fdb.introSeen") } }

    init() {
        let defaults = UserDefaults.standard
        repoPath = defaults.string(forKey: "fdb.repoPath") ?? ""
        pythonPath = defaults.string(forKey: "fdb.pythonPath") ?? "/usr/bin/python3"
        fdbHome = defaults.string(forKey: "fdb.fdbHome") ?? ""
        // Explicit re-entry (Dashboard / Settings) only lasts for this
        // launch: a stored true would force the wizard on every start,
        // even with every step Done. The isComplete gate reopens it when
        // a step is genuinely unfinished.
        showWalkthrough = false
        walkthroughDismissed = defaults.bool(forKey: "fdb.walkthroughDismissed")
        introSeen = defaults.bool(forKey: "fdb.introSeen")
    }

    /// Explicit values, without reading or writing UserDefaults: the
    /// test seam. didSet does not fire during initialization, so this
    /// init never persists anything.
    init(repoPath: String = "", pythonPath: String = "/usr/bin/python3",
         fdbHome: String = "", showWalkthrough: Bool = false,
         walkthroughDismissed: Bool = false, introSeen: Bool = false) {
        self.repoPath = repoPath
        self.pythonPath = pythonPath
        self.fdbHome = fdbHome
        self.showWalkthrough = showWalkthrough
        self.walkthroughDismissed = walkthroughDismissed
        self.introSeen = introSeen
    }

    /// The folder state.json lives in: the configured one, or the tool's own default.
    var homeFolder: String {
        if !fdbHome.isEmpty { return (fdbHome as NSString).expandingTildeInPath }
        return (NSHomeDirectory() as NSString).expandingTildeInPath + "/.fuck_data_brokers"
    }

    /// The review page `letters` writes for the unsent drafts. The app
    /// only ever opens it; it never writes or removes it.
    var sendPageFile: String { homeFolder + "/outbox/send.html" }
    var stateFile: String { homeFolder + "/state.json" }
    var mailFile: String { homeFolder + "/mail.json" }
    var autoLogFile: String { homeFolder + "/auto.log" }
    var appLogFile: String { homeFolder + "/fdb-app.log" }
    var plistFile: String {
        (NSHomeDirectory() as NSString).expandingTildeInPath
            + "/Library/LaunchAgents/dev.databrokers.fdb-auto.plist"
    }

    /// The tool bundled in the .app (Contents/Resources/fdb/), when this is a bundled build.
    var bundledLauncher: String? {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("fdb/fuck_data_brokers.py") else { return nil }
        return url.path
    }

    /// How to start the tool: a checkout launcher when configured, the bundled copy next,
    /// the installed package otherwise (D1).
    nonisolated static func program(repoPath: String, pythonPath: String, bundledLauncher: String?) -> [String] {
        let launcher = (repoPath as NSString).appendingPathComponent("fuck_data_brokers.py")
        if !repoPath.isEmpty && FileManager.default.isReadableFile(atPath: launcher) {
            return [pythonPath, launcher]
        }
        if let bundledLauncher, FileManager.default.isReadableFile(atPath: bundledLauncher) {
            return [pythonPath, bundledLauncher]
        }
        return [pythonPath, "-m", "fuck_data_brokers"]
    }

    var program: [String] { Self.program(repoPath: repoPath, pythonPath: pythonPath, bundledLauncher: bundledLauncher) }

    var canRun: Bool { !program.contains("-m") }
}

struct ToolResult {
    let status: Int32
    let out: String
    let err: String
    var ok: Bool { status == 0 }
}

/// How a run is actually started: the real `Process` runner by default.
/// Tests inject a fake that records the call and returns a canned result,
/// so `run()`'s plumbing — what is piped, what is logged, what is
/// redacted — can be pinned without launching the CLI.
typealias ToolExecutor = @Sendable (_ program: [String], _ arguments: [String],
                                    _ environment: [String: String], _ stdin: String?) async -> ToolResult

@MainActor
final class Tool: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var logLines: [String] = []

    let config: Config
    private let executor: ToolExecutor

    init(config: Config, executor: ToolExecutor? = nil) {
        self.config = config
        self.executor = executor ?? { program, arguments, environment, stdin in
            await Tool.execute(program: program, arguments: arguments,
                               environment: environment, stdin: stdin)
        }
        logLines = AppLog.readTail(config.appLogFile, limit: AppLog.maxLines)
    }

    func say(_ line: String) {
        logLines = AppLog.cappedLines(existing: logLines, new: [AppLog.append(line, to: config.appLogFile)])
    }

    /// Run the tool with the given arguments, exactly as a person would type them. Nothing is invented here:
    /// the commands are the CLI's own, and their words are what come back. `secrets` are the
    /// values of secret fields on the screen that started the run; they are redacted from every logged line.
    @discardableResult
    func run(_ arguments: [String], stdin: String? = nil, secrets: [String] = []) async -> ToolResult {
        busy = true
        defer { busy = false }
        say(AppLog.redact("$ " + arguments.joined(separator: " "), secrets: secrets))
        let result = await executor(config.program, arguments,
                                    Self.environment(home: config.fdbHome), stdin)
        AppLog.logRun(arguments, status: result.status)
        for line in (result.out + result.err).split(separator: "\n", omittingEmptySubsequences: true) {
            say(AppLog.redact("  " + line, secrets: secrets))
        }
        if !result.ok { say("  (exit \(result.status))") }
        return result
    }

    static func environment(home: String) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        if !home.isEmpty { environment["FDB_HOME"] = (home as NSString).expandingTildeInPath }
        return environment
    }

    static func execute(program: [String], arguments: [String], environment: [String: String], stdin: String?) async -> ToolResult {
        await withCheckedContinuation { (continuation: CheckedContinuation<ToolResult, Never>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: program[0])
            process.arguments = Array(program.dropFirst()) + arguments
            process.environment = environment
            let outPipe = Pipe(), errPipe = Pipe(), inPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe
            process.standardInput = inPipe
            // A box, not a captured var: the pipe handlers run on other threads, and the box owns its data behind the lock.
            final class Sink: @unchecked Sendable {
                let lock = NSLock()
                var data = Data()
                func append(_ chunk: Data) { lock.lock(); data.append(chunk); lock.unlock() }
                func snapshot() -> Data { lock.lock(); defer { lock.unlock() }; return data }
            }
            let outSink = Sink(), errSink = Sink()
            outPipe.fileHandleForReading.readabilityHandler = { outSink.append($0.availableData) }
            errPipe.fileHandleForReading.readabilityHandler = { errSink.append($0.availableData) }
            process.terminationHandler = { _ in
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                let out = String(data: outSink.snapshot(), encoding: .utf8) ?? ""
                let err = String(data: errSink.snapshot(), encoding: .utf8) ?? ""
                continuation.resume(returning: ToolResult(status: process.terminationStatus, out: out, err: err))
            }
            do {
                try process.run()
                if let stdin {
                    try inPipe.fileHandleForWriting.write(contentsOf: Data(stdin.utf8))
                }
                inPipe.fileHandleForWriting.closeFile()
            } catch {
                continuation.resume(returning: ToolResult(status: -1, out: "", err: "Could not start the tool: \(error.localizedDescription). Check the repository folder and Python in Settings."))
            }
        }
    }
}
