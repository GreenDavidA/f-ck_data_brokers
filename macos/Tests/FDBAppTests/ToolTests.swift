// Tool.run plumbing, with the CLI faked: what is piped (program, argv,
// environment, stdin), what comes back, and what is written to the log.
// The real Process runner is never launched here.

import XCTest
@testable import FDBApp

/// Records each call and returns a canned result, behind a lock so the
/// executor closure stays @Sendable.
final class FakeExecutor: @unchecked Sendable {
    struct Call: Equatable {
        let program: [String]
        let arguments: [String]
        let environment: [String: String]
        let stdin: String?
    }

    private let lock = NSLock()
    private var recorded: [Call] = []
    private let result: ToolResult

    init(result: ToolResult) {
        self.result = result
    }

    var calls: [Call] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func execute(program: [String], arguments: [String], environment: [String: String], stdin: String?) async -> ToolResult {
        lock.lock()
        recorded.append(Call(program: program, arguments: arguments, environment: environment, stdin: stdin))
        lock.unlock()
        return result
    }
}

final class ToolTests: XCTestCase {

    @MainActor
    private func makeTool(result: ToolResult) -> (Tool, FakeExecutor, Config) {
        let home = NSTemporaryDirectory() + "fdb-home-\(UUID().uuidString)"
        let checkout = NSTemporaryDirectory() + "checkout-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: checkout, withIntermediateDirectories: true)
        try? "".write(toFile: checkout + "/fuck_data_brokers.py", atomically: true, encoding: .utf8)
        let config = Config()
        config.pythonPath = "/usr/bin/python3"
        config.repoPath = checkout
        config.fdbHome = home
        let fake = FakeExecutor(result: result)
        let tool = Tool(config: config, executor: { program, arguments, environment, stdin in
            await fake.execute(program: program, arguments: arguments, environment: environment, stdin: stdin)
        })
        return (tool, fake, config)
    }

    @MainActor
    func test_run_pipes_program_arguments_environment_and_stdin_exactly() async {
        let (tool, fake, config) = makeTool(result: ToolResult(status: 0, out: "letters written\n", err: ""))
        let result = await tool.run(["letters", "--limit", "3"], stdin: "Avery Exampleton\n", secrets: [])

        XCTAssertTrue(result.ok)
        XCTAssertEqual(result.out, "letters written\n")
        XCTAssertEqual(fake.calls.count, 1)
        let call = fake.calls[0]
        XCTAssertEqual(call.program, ["/usr/bin/python3", config.repoPath + "/fuck_data_brokers.py"])
        XCTAssertEqual(call.arguments, ["letters", "--limit", "3"])
        XCTAssertEqual(call.stdin, "Avery Exampleton\n")
        XCTAssertEqual(call.environment["FDB_HOME"], config.fdbHome)
        XCTAssertFalse(tool.busy, "busy clears when the run returns")
    }

    @MainActor
    func test_run_redacts_secrets_from_log_lines_and_the_log_file() async throws {
        let (tool, _, config) = makeTool(result: ToolResult(status: 0, out: "password is hunter2\n", err: "hunter2 again\n"))
        let result = await tool.run(["setup", "--mail"], stdin: "hunter2\n", secrets: ["hunter2"])

        XCTAssertTrue(result.out.contains("hunter2"), "the caller still gets the tool's raw words")
        XCTAssertFalse(tool.logLines.joined(separator: "\n").contains("hunter2"),
                       "no logged line may carry a secret")
        XCTAssertTrue(tool.logLines.contains { $0.contains("[redacted]") })
        let fileText = try String(contentsOfFile: config.appLogFile, encoding: .utf8)
        XCTAssertFalse(fileText.contains("hunter2"), "the log file is redacted too")
    }

    @MainActor
    func test_run_reports_nonzero_status_with_an_exit_line() async {
        let (tool, _, _) = makeTool(result: ToolResult(status: 2, out: "bad\n", err: "worse\n"))
        let result = await tool.run(["status"])

        XCTAssertEqual(result.status, 2)
        XCTAssertFalse(result.ok)
        XCTAssertTrue(tool.logLines.contains { $0.hasSuffix("  bad") })
        XCTAssertTrue(tool.logLines.contains { $0.hasSuffix("  worse") }, "stderr is logged after stdout")
        XCTAssertTrue(tool.logLines.contains { $0.hasSuffix("  (exit 2)") })
        XCTAssertFalse(tool.busy)
    }

    @MainActor
    func test_environment_sets_FDB_HOME_only_when_a_home_is_given() {
        XCTAssertEqual(Tool.environment(home: "/tmp/fdb-home-test")["FDB_HOME"], "/tmp/fdb-home-test")
        XCTAssertEqual(Tool.environment(home: "~/fdb-home-test")["FDB_HOME"],
                       ("~/fdb-home-test" as NSString).expandingTildeInPath)
        XCTAssertEqual(Tool.environment(home: "")["FDB_HOME"],
                       ProcessInfo.processInfo.environment["FDB_HOME"],
                       "an empty home adds nothing: the inherited environment passes through")
    }
}
