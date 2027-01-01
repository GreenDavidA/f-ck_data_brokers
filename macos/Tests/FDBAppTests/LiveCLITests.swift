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
// `brokers` downloads a live list, so the letters/forms contracts are
// seeded with `me-` (hand-added) brokers only — `roster.outdated`
// treats an all-`me-` list as current, so `keep_current` never
// downloads. `auto` and `optout-all --preview` load the bundled
// regional list instead (local files, no network) and are smoke-tested
// for that reason. Mailbox `--remember` is never used: it writes to
// the real Keychain.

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

    private func seedBrokers(delta: Bool = false) throws {
        var state = try loadState()
        var brokers: [String: [String: Any]] = [
            "me-alpha": ["name": "Alpha Example Broker", "email": "privacy@alpha.example.com",
                         "website": "https://alpha.example.com"],
            "me-beta": ["name": "Beta Example Broker", "email": "privacy@beta.example.com",
                        "website": "https://beta.example.com"],
            "me-gamma": ["name": "Gamma Example Broker", "email": "",
                         "website": "https://gamma.example.com"],
        ]
        if delta {
            brokers["me-delta"] = ["name": "Delta Example Broker", "email": "privacy@delta.example.com",
                                   "website": "https://delta.example.com", "business": true]
        }
        state["brokers"] = brokers
        let data = try JSONSerialization.data(withJSONObject: state)
        try data.write(to: URL(fileURLWithPath: home + "/state.json"))
    }

    private func formsRun(text: [String: String] = [:], toggles: [String: Bool] = [:]) -> Run {
        var mergedText = ["limit": "10"]
        mergedText.merge(text) { _, new in new }
        return LetterScreens.forms.build(Values(text: mergedText, toggles: toggles), Facts())
    }

    private func firstRequestRef() throws -> String {
        let state = try loadState()
        let requests = try XCTUnwrap(state["requests"] as? [String: [String: Any]])
        return try XCTUnwrap(requests.keys.sorted().first)
    }

    private func requestRef(forBroker broker: String) throws -> String {
        let state = try loadState()
        let requests = try XCTUnwrap(state["requests"] as? [String: [String: Any]])
        return try XCTUnwrap(requests.first { $0.value["broker"] as? String == broker }?.key,
                             "no request for \(broker)")
    }

    private func requestState(_ ref: String) throws -> String? {
        let state = try loadState()
        let requests = try XCTUnwrap(state["requests"] as? [String: [String: Any]])
        return requests[ref]?["state"] as? String
    }

    private func requestSentAt(_ ref: String) throws -> Int {
        let state = try loadState()
        let requests = try XCTUnwrap(state["requests"] as? [String: [String: Any]])
        return requests[ref]?["sent_at"] as? Int ?? 0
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

    func test_letters_registered_flag_writes_nothing_for_unregistered_seeded_brokers() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(lettersRun(toggles: ["registered": true]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("No new letters to write"), "me- brokers are not on a registry:\n\(result.out)")
        XCTAssertEqual(try draftBrokers(), [])
    }

    func test_letters_everything_with_match_writes_the_named_broker() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(lettersRun(text: ["match": "Alpha"], toggles: ["everything": true]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("You asked for everything"), "--everything with a match must be piped:\n\(result.out)")
        XCTAssertEqual(try draftBrokers(), ["me-alpha"])
    }

    func test_letters_second_run_writes_nothing_once_drafted() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let result = await run(lettersRun())
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("No new letters to write"), "drafted brokers must not be written twice:\n\(result.out)")
        XCTAssertEqual(try draftBrokers(), ["me-alpha", "me-beta"])
    }

    func test_letters_business_on_includes_the_work_contact_seller() async throws {
        try await saveProfile()
        try seedBrokers(delta: true)
        let toggle = YouScreens.business.build(Values(text: ["switch": "on"], toggles: [:]), Facts())
        let toggleResult = await run(toggle)
        XCTAssertEqual(toggleResult.status, 0)
        let result = await run(lettersRun())
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(try draftBrokers(), ["me-alpha", "me-beta", "me-delta"])
    }

    func test_letters_after_registered_on_state_writes_nothing() async throws {
        try await saveProfile()
        try seedBrokers()
        let toggle = YouScreens.registered.build(Values(text: ["switch": "on"], toggles: [:]), Facts())
        let toggleResult = await run(toggle)
        XCTAssertEqual(toggleResult.status, 0)
        let result = await run(lettersRun())
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("No new letters to write"))
        XCTAssertEqual(try draftBrokers(), [])
    }

    // MARK: Seeded-list forms contract

    func test_forms_screen_writes_form_sheet_for_no_email_broker() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(formsRun())
        XCTAssertEqual(result.status, 0, "forms refused the seeded run:\n\(result.out)\n\(result.err)")
        XCTAssertTrue(result.out.contains("1 broker insists on their own form"))
        XCTAssertEqual(try draftBrokers(), ["me-gamma"], "only the no-email broker gets a form")
        let page = home + "/outbox/forms.html"
        XCTAssertTrue(FileManager.default.isReadableFile(atPath: page), "forms must write the page the app opens")
        XCTAssertTrue(try String(contentsOfFile: page).contains("Gamma Example Broker"))
    }

    func test_forms_match_alpha_writes_nothing() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(formsRun(text: ["match": "Alpha"]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("No form-only brokers matching \"Alpha\""), "Alpha has an email:\n\(result.out)")
        XCTAssertEqual(try draftBrokers(), [])
    }

    func test_forms_match_gamma_writes_gamma() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(formsRun(text: ["match": "Gamma"]))
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(try draftBrokers(), ["me-gamma"])
    }

    func test_forms_kind_unsorted_writes_gamma() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(formsRun(text: ["type": "unsorted"]))
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(try draftBrokers(), ["me-gamma"])
    }

    func test_forms_kind_people_search_writes_nothing() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(formsRun(text: ["type": "people-search"]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("No form-only brokers waiting"))
        XCTAssertEqual(try draftBrokers(), [])
    }

    func test_forms_registered_writes_nothing() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(formsRun(toggles: ["registered": true]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("No form-only brokers waiting"))
        XCTAssertEqual(try draftBrokers(), [])
    }

    func test_forms_limit_zero_shows_forms_already_waiting() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(formsRun())
        let result = await run(formsRun(text: ["limit": "0"]))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("1 broker insists on their own form"), "limit 0 shows waiting forms:\n\(result.out)")
        XCTAssertEqual(try draftBrokers(), ["me-gamma"])
    }

    func test_forms_after_letters_still_writes_the_no_email_broker() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let result = await run(formsRun())
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(try draftBrokers(), ["me-alpha", "me-beta", "me-gamma"])
    }

    // MARK: Broker list screens

    func test_add_screen_adds_a_broker_with_a_website() async throws {
        try await saveProfile()
        try seedBrokers()
        let built = BrokerScreens.add.build(Values(text: ["name": "New Example Broker",
                                                          "email": "privacy@new.example.com",
                                                          "website": "https://new.example.com"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "add refused the screen's argv:\n\(result.out)\n\(result.err)")
        XCTAssertTrue(result.out.contains("Added me-"))
        let brokers = try XCTUnwrap(try loadState()["brokers"] as? [String: [String: Any]])
        XCTAssertTrue(brokers.values.contains { ($0["name"] as? String) == "New Example Broker" })
    }

    func test_add_screen_adds_a_broker_without_a_website() async throws {
        try await saveProfile()
        try seedBrokers()
        let built = BrokerScreens.add.build(Values(text: ["name": "Plain Example Broker",
                                                          "email": "privacy@plain.example.com"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Added me-"))
    }

    func test_add_bad_email_is_refused_by_the_cli() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(["add", "Bad Example", "not-an-email"])
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.out.contains("A broker needs a name and a privacy email address"))
    }

    func test_find_by_name_and_by_kind() async throws {
        try await saveProfile()
        try seedBrokers()
        let byName = BrokerScreens.find.build(Values(text: ["text": "Alpha"], toggles: [:]), Facts())
        let nameResult = await run(byName)
        XCTAssertEqual(nameResult.status, 0)
        XCTAssertTrue(nameResult.out.contains("Alpha Example Broker"))
        XCTAssertTrue(nameResult.out.contains("1 broker matches"))
        let byKind = BrokerScreens.find.build(Values(text: ["type": "unsorted"], toggles: [:]), Facts())
        let kindResult = await run(byKind)
        XCTAssertTrue(kindResult.out.contains("3 brokers match"))
        let none = BrokerScreens.find.build(Values(text: ["type": "people-search"], toggles: [:]), Facts())
        let noneResult = await run(none)
        XCTAssertTrue(noneResult.out.contains("0 brokers match"))
        let registered = BrokerScreens.find.build(Values(text: [:], toggles: ["registered": true]), Facts())
        let registeredResult = await run(registered)
        XCTAssertTrue(registeredResult.out.contains("0 brokers match"))
        let byOptout = BrokerScreens.find.build(Values(text: ["optout": "form"], toggles: [:]), Facts())
        let optoutResult = await run(byOptout)
        XCTAssertTrue(optoutResult.out.contains("Gamma Example Broker"))
    }

    func test_types_lists_the_seeded_kinds() async throws {
        try await saveProfile()
        try seedBrokers(delta: true)
        let result = await run(BrokerScreens.types.build(Values(text: [:], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("work-contacts"))
        XCTAssertTrue(result.out.contains("unsorted"))
    }

    func test_business_screen_roundtrip() async throws {
        try await saveProfile()
        try seedBrokers(delta: true)
        let blank = await run(YouScreens.business.build(Values(text: [:], toggles: [:]), Facts()))
        XCTAssertEqual(blank.status, 0)
        XCTAssertTrue(blank.out.contains("sell work contacts"))
        let on = await run(YouScreens.business.build(Values(text: ["switch": "on"], toggles: [:]), Facts()))
        XCTAssertEqual(on.status, 0)
        XCTAssertEqual(try loadState()["business"] as? Bool, true)
        let off = await run(YouScreens.business.build(Values(text: ["switch": "off"], toggles: [:]), Facts()))
        XCTAssertEqual(off.status, 0)
        XCTAssertEqual(try loadState()["business"] as? Bool, false)
    }

    func test_registered_screen_roundtrip() async throws {
        try await saveProfile()
        try seedBrokers()
        let on = await run(YouScreens.registered.build(Values(text: ["switch": "on"], toggles: [:]), Facts()))
        XCTAssertEqual(on.status, 0)
        XCTAssertEqual(try loadState()["registered"] as? Bool, true)
        let off = await run(YouScreens.registered.build(Values(text: ["switch": "off"], toggles: [:]), Facts()))
        XCTAssertEqual(off.status, 0)
        XCTAssertEqual(try loadState()["registered"] as? Bool, false)
    }

    func test_apps_screen_off_then_on() async throws {
        try await saveProfile()
        try seedBrokers()
        let off = await run(BrokerScreens.apps.build(Values(text: ["mode": "off"], toggles: [:]), Facts()))
        XCTAssertEqual(off.status, 0)
        XCTAssertTrue(off.out.contains("OFF"))
        let on = await run(BrokerScreens.apps.build(Values(text: ["mode": "on"], toggles: [:]), Facts()))
        XCTAssertEqual(on.status, 0)
        XCTAssertTrue(on.out.contains("ON only when named"))
    }

    func test_skip_by_name_blocks_letters_then_undo_restores() async throws {
        try await saveProfile()
        try seedBrokers()
        let skip = await run(BrokerScreens.skip.build(Values(text: ["text": "Alpha"], toggles: [:]), Facts()))
        XCTAssertEqual(skip.status, 0)
        XCTAssertEqual(try loadState()["skip"] as? [String], ["me-alpha"])
        _ = await run(lettersRun())
        XCTAssertEqual(try draftBrokers(), ["me-beta"])
        let undo = await run(BrokerScreens.skip.build(Values(text: ["text": "Alpha"], toggles: ["undo": true]), Facts()))
        XCTAssertEqual(undo.status, 0)
        XCTAssertEqual(try loadState()["skip"] as? [String], [])
    }

    func test_skip_by_reference_drops_the_draft() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let ref = try requestRef(forBroker: "me-alpha")
        let result = await run(BrokerScreens.skip.build(Values(text: ["text": ref], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(try draftBrokers(), ["me-beta"])
        XCTAssertEqual(try loadState()["skip"] as? [String], ["me-alpha"])
    }

    func test_fix_email_then_undo() async throws {
        try await saveProfile()
        try seedBrokers()
        let fix = BrokerScreens.fix.build(Values(text: ["text": "Alpha Example",
                                                        "email": "corrected@alpha.example.com"], toggles: [:]), Facts())
        let fixResult = await run(fix)
        XCTAssertEqual(fixResult.status, 0)
        let brokers = try XCTUnwrap(try loadState()["brokers"] as? [String: [String: Any]])
        XCTAssertEqual(brokers["me-alpha"]?["email"] as? String, "corrected@alpha.example.com")
        let undo = BrokerScreens.fix.build(Values(text: ["text": "Alpha Example"], toggles: ["undo": true]), Facts())
        let undoResult = await run(undo)
        XCTAssertEqual(undoResult.status, 0)
        let fixed = try loadState()["fixed"] as? [String: Any]
        XCTAssertTrue(fixed?.isEmpty == true || fixed == nil)
    }

    func test_fix_without_a_correction_is_refused() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(BrokerScreens.fix.build(Values(text: ["text": "Alpha Example"], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.out.contains("Give the corrected email address"))
    }

    func test_fix_unknown_broker_is_refused() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(BrokerScreens.fix.build(Values(text: ["text": "No Such Broker",
                                                                     "email": "x@y.example.com"], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.out.contains("None matches"))
    }

    func test_control_no_match_is_refused() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(LetterScreens.control.build(Values(text: ["name": "Example"], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.out.contains("No matching local control"))
    }

    func test_telecom_verizon_with_a_phone_writes_a_draft() async throws {
        try await saveProfile()
        try seedBrokers()
        let built = BrokerScreens.telecom.build(Values(text: ["text": "Verizon", "phone": "+1-555-0100"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "telecom refused the carrier and phone:\n\(result.out)\n\(result.err)")
        XCTAssertTrue(result.out.contains("Verizon is yours"))
        XCTAssertTrue(try draftBrokers().contains("tel-verizon"))
    }

    func test_telecom_unknown_carrier_is_refused() async throws {
        try await saveProfile()
        try seedBrokers()
        let built = BrokerScreens.telecom.build(Values(text: ["text": "Bell", "phone": "+1-555-0100"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.out.contains("No phone company on the list"))
    }

    func test_more_and_update_answer_without_changing_anything() async throws {
        try await saveProfile()
        try seedBrokers()
        let more = await run(SeeScreens.more.build(Values(text: [:], toggles: [:]), Facts()))
        XCTAssertEqual(more.status, 0)
        XCTAssertFalse(more.out.isEmpty)
        let update = await run(YouScreens.update.build(Values(text: [:], toggles: [:]), Facts()))
        XCTAssertEqual(update.status, 0)
        XCTAssertFalse(update.out.isEmpty)
    }

    // MARK: Sent, reply and form follow-through

    func test_sent_screen_marks_one_ref_sent() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let ref = try firstRequestRef()
        let result = await run(LetterScreens.recordSent.build(Values(text: ["refs": ref], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Marked as sent: \(ref)"))
        XCTAssertGreaterThan(try requestSentAt(ref), 0)
    }

    func test_sent_all_marks_every_draft() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let result = await run(LetterScreens.recordSent.build(Values(text: ["refs": "all"], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Marked as sent:"))
        let state = try loadState()
        let requests = try XCTUnwrap(state["requests"] as? [String: [String: Any]])
        XCTAssertTrue(requests.values.allSatisfy { ($0["sent_at"] as? Int ?? 0) > 0 })
    }

    func test_sent_again_marks_nothing() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let ref = try firstRequestRef()
        _ = await run(LetterScreens.recordSent.build(Values(text: ["refs": ref], toggles: [:]), Facts()))
        let again = await run(LetterScreens.recordSent.build(Values(text: ["refs": ref], toggles: [:]), Facts()))
        XCTAssertEqual(again.status, 0)
        XCTAssertTrue(again.out.contains("Marked as sent: nothing"))
    }

    func test_sent_bogus_ref_is_refused() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(LetterScreens.recordSent.build(Values(text: ["refs": "req-bogus"], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.out.contains("No request with reference req-bogus"))
    }

    func test_reply_with_a_ref_marks_the_request_done() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let ref = try firstRequestRef()
        _ = await run(LetterScreens.recordSent.build(Values(text: ["refs": ref], toggles: [:]), Facts()))
        let built = ReplyScreens.reply.build(Values(text: ["ref": ref,
                                                           "paste": "We have deleted your data for \(ref). Thank you."], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "reply refused the pasted answer:\n\(result.out)\n\(result.err)")
        XCTAssertEqual(try requestState(ref), "done")
    }

    func test_reply_bogus_ref_is_refused() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(ReplyScreens.reply.build(Values(text: ["ref": "req-bogus",
                                                                      "paste": "We have deleted your data."], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.out.contains("No request with reference req-bogus"))
    }

    func test_reply_empty_paste_is_refused() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let ref = try firstRequestRef()
        let result = await run(["reply", ref], stdin: ".\n")
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.out.contains("That reply is empty"))
    }

    func test_noid_carries_a_form_draft_past_the_id_wall() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(formsRun())
        let ref = try firstRequestRef()
        let result = await run(ReplyScreens.noid.build(Values(text: ["ref": ref], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0, "noid refused the form draft:\n\(result.out)\n\(result.err)")
        XCTAssertEqual(try requestState(ref), "id_wall")
    }

    func test_formproblem_broken_then_retry_then_details() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(formsRun())
        let ref = try firstRequestRef()
        let broken = await run(ReplyScreens.formproblem.build(Values(text: ["ref": ref, "reason": "broken"], toggles: [:]), Facts()))
        XCTAssertEqual(broken.status, 0)
        XCTAssertEqual(try requestState(ref), "form_blocked")
        let retry = await run(ReplyScreens.formproblem.build(Values(text: ["ref": ref, "reason": "retry"], toggles: [:]), Facts()))
        XCTAssertEqual(retry.status, 0)
        XCTAssertEqual(try requestState(ref), "draft")
        let details = await run(ReplyScreens.formproblem.build(Values(text: ["ref": ref, "reason": "details"], toggles: [:]), Facts()))
        XCTAssertEqual(details.status, 0)
        XCTAssertEqual(try requestState(ref), "form_blocked")
    }

    func test_formproblem_and_noid_and_checkform_bogus_refs_are_refused() async throws {
        try await saveProfile()
        try seedBrokers()
        let noid = await run(ReplyScreens.noid.build(Values(text: ["ref": "req-bogus"], toggles: [:]), Facts()))
        XCTAssertEqual(noid.status, 1)
        XCTAssertTrue(noid.out.contains("No request with reference req-bogus"))
        let problem = await run(ReplyScreens.formproblem.build(Values(text: ["ref": "req-bogus", "reason": "broken"], toggles: [:]), Facts()))
        XCTAssertEqual(problem.status, 1)
        let check = await run(ReplyScreens.checkform.build(Values(text: ["ref": "req-bogus"], toggles: [:]), Facts()))
        XCTAssertEqual(check.status, 1)
        XCTAssertTrue(check.out.contains("No request with reference req-bogus"))
    }

    // MARK: Seeing where things stand

    func test_status_json_reports_the_seeded_counts() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(SeeScreens.status.build(Values(text: [:], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(result.out.utf8)) as? [String: Any])
        XCTAssertEqual(json["you"] as? String, "Avery Exampleton")
        XCTAssertEqual(json["brokers_known"] as? Int, 3)
        XCTAssertEqual(json["brokers_with_email"] as? Int, 2)
        XCTAssertEqual(json["requests"] as? Int, 0)
    }

    func test_list_hide_masks_companies_and_html_writes_a_page() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let hidden = await run(SeeScreens.list.build(Values(text: ["page": "1"], toggles: ["hide": true]), Facts()))
        XCTAssertEqual(hidden.status, 0)
        XCTAssertTrue(hidden.out.contains("company 1"), "hide must mask the company names:\n\(hidden.out)")
        XCTAssertFalse(hidden.out.contains("Alpha Example Broker"))
        let html = await run(SeeScreens.list.build(Values(text: ["page": "1"], toggles: ["html": true]), Facts()))
        XCTAssertEqual(html.status, 0)
        XCTAssertTrue(FileManager.default.isReadableFile(atPath: home + "/outbox/status.html"))
    }

    func test_list_theirs_notes_the_brokers_number() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let ref = try firstRequestRef()
        let result = await run(SeeScreens.list.build(Values(text: ["page": "1", "theirsRef": ref, "theirsNumber": "NUM-1"], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Noted:"))
        let state = try loadState()
        let requests = try XCTUnwrap(state["requests"] as? [String: [String: Any]])
        XCTAssertEqual(requests[ref]?["their_ref"] as? String, "NUM-1")
    }

    func test_list_match_with_no_requests_says_so() async throws {
        try await saveProfile()
        try seedBrokers()
        _ = await run(lettersRun())
        let result = await run(SeeScreens.list.build(Values(text: ["page": "1", "text": "NoSuch"], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("No requests to a company whose name contains"))
    }

    func test_teach_then_share_roundtrip() async throws {
        try await saveProfile()
        let taught = await run(ReplyScreens.teach.build(Values(text: ["kind": "done", "phrase": "we have deleted"], toggles: [:]), Facts()))
        XCTAssertEqual(taught.status, 0)
        XCTAssertTrue(taught.out.contains("Learned."))
        let shared = await run(ReplyScreens.share.build(Values(text: [:], toggles: [:]), Facts()))
        XCTAssertEqual(shared.status, 0)
        XCTAssertTrue(shared.out.contains("done: we have deleted"))
    }

    func test_chase_fresh_home_has_nothing_to_chase() async throws {
        try await saveProfile()
        try seedBrokers()
        let result = await run(LetterScreens.chase.build(Values(text: [:], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Nobody to chase today"))
    }

    // MARK: Profile, mailbox and standing decisions

    func test_profile_email2_with_reply_only_is_saved() async throws {
        let built = YouScreens.profile.build(Values(text: ["name": "Avery Exampleton", "email": "avery@example.com",
                                                           "email2": "second@example.com",
                                                           "country": "United States", "city": "Salem", "region": "Oregon",
                                                           "place": "oregon"], toggles: ["reply_only": true]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "setup refused the second address:\n\(result.out)\n\(result.err)")
        let profile = try XCTUnwrap(try loadState()["profile"] as? [String: Any])
        XCTAssertEqual(profile["email2"] as? String, "second@example.com")
        XCTAssertEqual(profile["reply_only"] as? Bool, true)
    }

    func test_profile_dash_clears_saved_second_address_and_domains() async throws {
        let first = YouScreens.profile.build(Values(text: ["name": "Avery Exampleton", "email": "avery@example.com",
                                                           "email2": "second@example.com",
                                                           "alias_domain": "alias.example.com",
                                                           "country": "United States", "city": "Salem", "region": "Oregon",
                                                           "place": "oregon"], toggles: ["reply_only": true]), Facts())
        let firstResult = await run(first)
        XCTAssertEqual(firstResult.status, 0)
        let cleared = YouScreens.profile.build(Values(text: ["name": "Avery Exampleton", "email": "avery@example.com",
                                                             "email2": "-", "alias_domain": "-", "own_domain": "-",
                                                             "country": "United States", "city": "Salem", "region": "Oregon",
                                                             "place": "oregon"], toggles: ["reply_only": true]), Facts())
        let result = await run(cleared)
        XCTAssertEqual(result.status, 0, "re-setup with dashes refused:\n\(result.out)\n\(result.err)")
        let profile = try XCTUnwrap(try loadState()["profile"] as? [String: Any])
        XCTAssertNil(profile["email2"], "a dash must clear the saved second address")
        XCTAssertNil(profile["alias_domain"], "a dash must clear the saved catch-all domain")
        XCTAssertNil(profile["own_domain"], "a dash must clear the saved own domain")
        XCTAssertEqual(profile["name"] as? String, "Avery Exampleton")
    }

    func test_mailbox_smtp_screen_saves_the_servers() async throws {
        try await saveProfile()
        let built = YouScreens.mailbox.build(Values(text: ["provider": "smtp",
                                                           "smtp_server": "smtp.example.com:587", "smtp_security": "starttls",
                                                           "smtp_user": "avery@example.com",
                                                           "imap_server": "imap.example.com:993", "imap_security": "ssl",
                                                           "imap_user": "avery@example.com"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "setup --mail smtp refused the screen's answers:\n\(result.out)\n\(result.err)")
        let mail = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(contentsOf: URL(fileURLWithPath: home + "/mail.json"))) as? [String: Any])
        XCTAssertEqual(mail["transport"] as? String, "smtp")
        XCTAssertEqual((mail["SMTP"] as? [String: Any])?["server"] as? String, "smtp.example.com:587")
        XCTAssertEqual((mail["IMAP"] as? [String: Any])?["server"] as? String, "imap.example.com:993")
        XCTAssertNil(mail["remember"], "no save checkbox: nothing is remembered")
    }

    func test_mailbox_bridge_screen_saves_the_servers() async throws {
        try await saveProfile()
        let built = YouScreens.mailbox.build(Values(text: ["provider": "bridge",
                                                           "smtp_server": "127.0.0.1:1025", "smtp_security": "starttls",
                                                           "smtp_user": "avery@proton.me",
                                                           "imap_server": "127.0.0.1:1143", "imap_security": "ssl",
                                                           "imap_user": "avery@proton.me"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "setup --mail bridge refused:\n\(result.out)\n\(result.err)")
        let mail = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(contentsOf: URL(fileURLWithPath: home + "/mail.json"))) as? [String: Any])
        XCTAssertEqual(mail["transport"] as? String, "smtp")
        XCTAssertEqual((mail["SMTP"] as? [String: Any])?["server"] as? String, "127.0.0.1:1025")
    }

    func test_mailbox_bad_port_is_refused() async throws {
        try await saveProfile()
        let built = YouScreens.mailbox.build(Values(text: ["provider": "smtp",
                                                           "smtp_server": "smtp.example.com:notaport", "smtp_security": "starttls",
                                                           "smtp_user": "avery@example.com",
                                                           "imap_server": "imap.example.com:993", "imap_security": "ssl",
                                                           "imap_user": "avery@example.com"], toggles: [:]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.out.contains("must be a port number between 1 and 65535"))
    }

    func test_language_de_is_refused_for_an_oregon_profile() async throws {
        try await saveProfile()
        let de = await run(YouScreens.language.build(Values(text: ["language": "de"], toggles: [:]), Facts()))
        XCTAssertEqual(de.status, 1)
        XCTAssertTrue(de.out.contains("only for people who chose"))
        let en = await run(YouScreens.language.build(Values(text: ["language": "en"], toggles: [:]), Facts()))
        XCTAssertEqual(en.status, 0)
    }

    func test_simplelogin_auto_id_and_off() async throws {
        try await saveProfile()
        let off = await run(YouScreens.simplelogin.build(Values(text: ["mode": "off"], toggles: [:]), Facts()))
        XCTAssertEqual(off.status, 0)
        XCTAssertNil(try loadState()["simplelogin"], "off leaves no SimpleLogin setting")
        let auto = await run(YouScreens.simplelogin.build(Values(text: ["mode": "auto"], toggles: [:]), Facts()))
        XCTAssertEqual(auto.status, 0)
        XCTAssertEqual((try loadState()["simplelogin"] as? [String: Any])?["choice"] as? String, "auto")
        let byId = await run(YouScreens.simplelogin.build(Values(text: ["mode": "ID", "alias_id": "42"], toggles: [:]), Facts()))
        XCTAssertEqual(byId.status, 0)
        XCTAssertEqual((try loadState()["simplelogin"] as? [String: Any])?["choice"] as? String, "42")
    }

    func test_password_blank_skips_the_check() async throws {
        let result = await run(YouScreens.leakCheck.build(Values(text: ["password": ""], toggles: [:]), Facts()))
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.out.contains("Nothing checked"))
    }

    func test_send_and_inbox_without_a_profile_are_refused() async throws {
        let send = await run(LetterScreens.send.build(Values(text: ["limit": "20"], toggles: [:]), Facts()))
        XCTAssertEqual(send.status, 1)
        XCTAssertTrue(send.out.contains("Tell me who you are first"))
        let inbox = await run(ReplyScreens.inbox.build(Values(text: [:], toggles: [:]), Facts()))
        XCTAssertEqual(inbox.status, 1)
        XCTAssertTrue(inbox.out.contains("Tell me who you are first"))
    }

    func test_send_with_no_drafts_and_inbox_without_a_mailbox() async throws {
        try await saveProfile()
        try seedBrokers()
        let send = await run(LetterScreens.send.build(Values(text: ["limit": "20"], toggles: [:]), Facts()))
        XCTAssertEqual(send.status, 0)
        XCTAssertTrue(send.out.contains("No email is waiting for automatic sending"))
        let inbox = await run(ReplyScreens.inbox.build(Values(text: [:], toggles: [:]), Facts()))
        XCTAssertEqual(inbox.status, 1)
        XCTAssertTrue(inbox.out.contains("I do not know your provider"))
    }

    // MARK: Bundled-list routines (local files, no network)

    func test_auto_writes_letters_from_the_bundled_list() async throws {
        try await saveProfile()
        let built = LetterScreens.auto.build(Values(text: ["limit": "1"], toggles: ["send": false, "inbox": false]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "auto refused:\n\(result.out)\n\(result.err)")
        XCTAssertTrue(result.out.contains("Letters written:"))
        XCTAssertFalse(try draftBrokers().isEmpty, "auto must write at least one letter")
    }

    func test_optout_all_preview_lists_the_regional_coverage() async throws {
        try await saveProfile()
        let built = LetterScreens.optoutAll.build(Values(text: [:], toggles: ["preview": true]), Facts())
        let result = await run(built)
        XCTAssertEqual(result.status, 0, "optout-all --preview refused:\n\(result.out)\n\(result.err)")
        XCTAssertTrue(result.out.contains("Oregon"), "preview must name the profile's place:\n\(String(result.out.prefix(200)))")
    }
}
