// Live contract tests: the app's assumptions about the CLI, checked
// against the real CLI, not against a recorded string.
//
// MappingTests pins what each screen *would* pipe; these tests pipe it
// through `Tool.execute` into a throwaway FDB_HOME and assert what the
// tool actually does with it — the saved profile in state.json, the
// words on stdout. If an upstream sync reorders a prompt, these fail
// naming the screen whose `build` must change, before any user does.
//
// Kept on XCTest: they run a real subprocess. No network commands:
// `brokers` downloads a live list, so the letters contract is seeded
// with `me-` (hand-added) brokers only — `roster.outdated` treats an
// all-`me-` list as current, so `keep_current` never downloads.

import Foundation
import XCTest
@testable import FDBApp

@MainActor
final class LiveCLITests: XCTestCase {

    private var home = ""
    private var python = ""
    private var launcher = ""

    override func setUpWithError() throws {
        try super.setUpWithError()
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root = root.deletingLastPathComponent() }  // FDBAppTests -> Tests -> macos -> repo root
        launcher = root.appendingPathComponent("fuck_data_brokers.py").path
        guard FileManager.default.isReadableFile(atPath: launcher) else {
            throw XCTSkip("no checkout launcher at \(launcher)")
        }
        for candidate in ["/usr/bin/python3", "/opt/homebrew/bin/python3", "/usr/local/bin/python3"] {
            if FileManager.default.isExecutableFile(atPath: candidate) { python = candidate; break }
        }
        guard !python.isEmpty else { throw XCTSkip("no python3 on this machine") }
        home = NSTemporaryDirectory() + "fdb-live-" + UUID().uuidString
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: home)
        super.tearDown()
    }

    private func run(_ run: Run) async -> ToolResult {
        await Tool.execute(program: [python, launcher], arguments: run.argv,
                           environment: Tool.environment(home: home), stdin: run.stdin)
    }

    private func run(_ arguments: [String], stdin: String? = nil) async -> ToolResult {
        await Tool.execute(program: [python, launcher], arguments: arguments,
                           environment: Tool.environment(home: home), stdin: stdin)
    }

    private func saveProfile() async throws {
        let built = YouScreens.profile.build(
            Values(text: ["name": "Avery Exampleton", "email": "avery@example.com",
                          "country": "United States", "city": "Salem", "region": "Oregon",
                          "place": "oregon"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "setup refused the profile screen's answers:\n\(result.out)\n\(result.err)")
        XCTAssertTrue(result.out.contains("Saved."), "setup did not save:\n\(result.out)")
    }

    func test_profile_screen_answers_save_the_profile_the_app_reads() async throws {
        try await saveProfile()
        guard case .loaded(let summary) = StateFileLoader.load(fromPath: home + "/state.json") else {
            XCTFail("state.json after setup is not readable by the app's loader")
            return
        }
        XCTAssertTrue(summary.hasProfile)
        XCTAssertTrue(summary.placeValid)
        XCTAssertEqual(summary.name, "Avery Exampleton")
        XCTAssertEqual(summary.country, "United States")
        XCTAssertEqual(summary.city, "Salem")
        XCTAssertEqual(summary.region, "Oregon")
        XCTAssertEqual(summary.place, "oregon")
    }

    func test_status_after_setup_names_the_person() async throws {
        try await saveProfile()
        let result = await run(["status"])
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Avery Exampleton"), "status did not report the saved profile:\n\(result.out)")
    }

    func test_mailbox_clear_runs_without_a_mailbox() async throws {
        try await saveProfile()
        let built = YouScreens.mailbox.build(Values(text: ["provider": "clear"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "setup --mail clear refused:\n\(result.out)\n\(result.err)")
        XCTAssertTrue(result.out.contains("Cleared"), "clear did not say what it did:\n\(result.out)")
    }

    func test_blank_optout_template_is_accepted() async throws {
        let built = LetterScreens.blankOptout.build(
            Values(text: ["region": "cn", "lang": "", "kind": "removal"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "optout refused the blank template screen's argv:\n\(result.out)\n\(result.err)")
        XCTAssertFalse(result.out.isEmpty, "optout printed no template")
    }

    func test_list_over_a_fresh_home_reports_no_requests() async throws {
        let result = await run(["list"])
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("No requests yet"), "list over a fresh home:\n\(result.out)")
    }

    // MARK: Seeded-list letters contract

    private func loadState() throws -> [String: Any] {
        let data = try Data(contentsOf: URL(fileURLWithPath: home + "/state.json"))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func seedBrokers() throws {
        var state = try loadState()
        state["brokers"] = [
            "me-alpha": ["name": "Alpha Example Broker", "email": "privacy@alpha.example.com",
                         "website": "https://alpha.example.com"],
            "me-beta": ["name": "Beta Example Broker", "email": "privacy@beta.example.com",
                        "website": "https://beta.example.com"],
            "me-gamma": ["name": "Gamma Example Broker", "email": "",
                         "website": "https://gamma.example.com"],
        ]
        let data = try JSONSerialization.data(withJSONObject: state)
        try data.write(to: URL(fileURLWithPath: home + "/state.json"))
    }

    private func lettersRun(text: [String: String] = [:], toggles: [String: Bool] = [:]) -> Run {
        var mergedText = ["limit": "20"]
        mergedText.merge(text) { _, new in new }
        var mergedToggles = ["warning": true]
        mergedToggles.merge(toggles) { _, new in new }
        return LetterScreens.letters.build(
            Values(text: mergedText, toggles: mergedToggles), Facts(warningNeeded: true))
    }

    private func draftBrokers() throws -> [String] {
        let state = try loadState()
        let requests = try XCTUnwrap(state["requests"] as? [String: [String: Any]])
        return requests.values.compactMap { $0["broker"] as? String }.sorted()
    }

    func test_letters_screen_writes_drafts_for_seeded_me_brokers() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(lettersRun())
        XCTAssertEqual(result.status, 0, "letters refused the seeded run:\n\(result.out)\n\(result.err)")
        XCTAssertTrue(result.out.contains("Wrote 2 letters."), "letters did not write both emailed brokers:\n\(result.out)")
        XCTAssertEqual(try draftBrokers(), ["me-alpha", "me-beta"],
                       "the no-email broker must not get a letter; the two emailed ones must")
        XCTAssertEqual(try loadState()["letters_warning_accepted"] as? Bool, true,
                       "answering y must record the warning as accepted")
        let sendPage = home + "/outbox/send.html"
        XCTAssertTrue(FileManager.default.isReadableFile(atPath: sendPage),
                      "letters must write the review page the app opens")
        let page = try String(contentsOfFile: sendPage)
        XCTAssertTrue(page.contains("Alpha Example Broker"), "the review page must name the drafts")
        let drafts = try FileManager.default.contentsOfDirectory(atPath: home + "/outbox")
            .filter { $0.hasSuffix(".eml") }
        XCTAssertEqual(drafts.count, 2)
    }

    func test_letters_warning_refusal_writes_nothing() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(lettersRun(toggles: ["warning": false]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Nothing was written"), "answering n must write nothing:\n\(result.out)")
        XCTAssertEqual(try draftBrokers(), [])
    }

    func test_letters_match_filter_only_writes_the_named_broker() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(lettersRun(text: ["match": "Alpha"]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Wrote 1 letter."))
        XCTAssertEqual(try draftBrokers(), ["me-alpha"])
    }

    func test_letters_limit_one_writes_only_the_first_broker() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(lettersRun(text: ["limit": "1"]))
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(try draftBrokers(), ["me-alpha"], "brokers are taken in name order")
    }

    func test_letters_kind_filter_matches_unsorted_seeded_brokers() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(lettersRun(text: ["type": "unsorted"], toggles: ["kindEnabled": true]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Wrote 2 letters."))
        XCTAssertEqual(try draftBrokers(), ["me-alpha", "me-beta"])
    }

    func test_letters_kind_filter_people_search_matches_no_seeded_broker() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(lettersRun(text: ["type": "people-search"], toggles: ["kindEnabled": true]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("No new letters"), "no seeded broker is a people-search:\n\(result.out)")
        XCTAssertEqual(try draftBrokers(), [])
    }
}
