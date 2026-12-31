// The infrastructure facts the dashboard and Schedule screen read raw: plist parsing, mail.json facts,
// the app log's redaction and cap, the embedded place keys, bundled-tool resolution, and prerequisites.

import XCTest
@testable import FDBApp

final class InfraTests: XCTestCase {

    private func tempFile(_ name: String, contents: Data) throws -> String {
        let path = (NSTemporaryDirectory() as NSString).appendingPathComponent(name + "-" + UUID().uuidString)
        try contents.write(to: URL(fileURLWithPath: path))
        return path
    }

    func test_schedule_facts_parse_daily_and_interval_plists() throws {
        let daily = """
        <?xml version="1.0"?><plist version="1.0"><dict>
        <key>ProgramArguments</key><array><string>/usr/bin/python3</string><string>/x/fuck_data_brokers.py</string>
        <string>auto</string><string>--limit</string><string>42</string><string>--send</string><string>--inbox</string></array>
        <key>StartCalendarInterval</key><dict><key>Hour</key><integer>9</integer><key>Minute</key><integer>5</integer></dict>
        </dict></plist>
        """
        let facts = ScheduleFacts.parse(Data(daily.utf8))
        XCTAssertEqual(facts?.dailyAt, "09:05")
        XCTAssertNil(facts?.everyHours)
        XCTAssertTrue(facts?.send == true)
        XCTAssertTrue(facts?.inbox == true)
        XCTAssertEqual(facts?.limit, 42)

        let interval = """
        <?xml version="1.0"?><plist version="1.0"><dict>
        <key>ProgramArguments</key><array><string>python3</string><string>-m</string><string>fuck_data_brokers</string><string>auto</string></array>
        <key>StartInterval</key><integer>14400</integer>
        </dict></plist>
        """
        let intervalFacts = ScheduleFacts.parse(Data(interval.utf8))
        XCTAssertEqual(intervalFacts?.everyHours, 4)
        XCTAssertFalse(intervalFacts?.send == true)
        XCTAssertNil(ScheduleFacts.parse(Data("not a plist".utf8)))
    }

    @MainActor
    func test_send_page_file_is_the_outbox_page_letters_writes() {
        let config = Config()
        config.fdbHome = "/tmp/fdb-home-test"
        XCTAssertEqual(config.sendPageFile, "/tmp/fdb-home-test/outbox/send.html")
    }

    func test_schedule_extra_arguments_always_pass_limit_clamped() {
        XCTAssertEqual(Schedule.extraArguments(send: true, inbox: true, limit: 20),
                   ["--limit", "20", "--send", "--inbox"])
        XCTAssertEqual(Schedule.extraArguments(send: false, inbox: false, limit: 999),
                   ["--limit", "200"], "D7: --limit always, clamped 0–200")
        XCTAssertEqual(Schedule.extraArguments(send: false, inbox: false, limit: -3), ["--limit", "0"])
    }

    func test_schedule_plist_builds_daily_and_interval() {
        let daily = Schedule.buildPlist(programArguments: ["/usr/bin/python3", "/x/fuck_data_brokers.py", "auto"],
                                        at: "09:05", everyHours: 0, logPath: "/tmp/auto.log")
        XCTAssertEqual(daily["Label"] as? String, "dev.databrokers.fdb-auto")
        XCTAssertEqual(daily["StandardOutPath"] as? String, "/tmp/auto.log")
        XCTAssertEqual(daily["StartCalendarInterval"] as? [String: Int], ["Hour": 9, "Minute": 5])
        XCTAssertNil(daily["StartInterval"])
        let interval = Schedule.buildPlist(programArguments: ["python3", "-m", "fuck_data_brokers", "auto"],
                                           at: "09:00", everyHours: 4, logPath: "/tmp/auto.log")
        XCTAssertEqual(interval["StartInterval"] as? Int, 14400)
        XCTAssertNil(interval["StartCalendarInterval"])
        XCTAssertNil(Schedule.parseAt("25:00"))
        XCTAssertEqual(Schedule.parseAt("09:05")?.hour, 9)
    }

    func test_mail_facts_read_only_existence_and_remember() throws {
        let missing = (NSTemporaryDirectory() as NSString).appendingPathComponent("missing-\(UUID().uuidString).json")
        XCTAssertEqual(MailFacts.load(fromPath: missing), MailFacts())
        let remembered = try tempFile("mail-remembered", contents: Data(#"{"email": "a@b.c", "transport": "smtp", "remember": true}"#.utf8))
        XCTAssertEqual(MailFacts.load(fromPath: remembered), MailFacts(exists: true, remember: true, transport: "smtp"))
        let unremembered = try tempFile("mail-unremembered", contents: Data(#"{"email": "a@b.c", "transport": "smtp"}"#.utf8))
        XCTAssertEqual(MailFacts.load(fromPath: unremembered).remember, false)
    }

    func test_app_log_redacts_secrets_and_caps_lines() {
        XCTAssertEqual(AppLog.redact("password is hunter2, again hunter2", secrets: ["hunter2"]),
                   "password is [redacted], again [redacted]")
        XCTAssertEqual(AppLog.redact("nothing secret", secrets: ["", "hunter2"]), "nothing secret")
        XCTAssertEqual(AppLog.cappedLines(existing: ["a", "b"], new: ["c", "d"], limit: 3), ["b", "c", "d"])
    }

    func test_app_log_file_is_private_and_capped() throws {
        let path = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("fdb-app-test-\(UUID().uuidString)/fdb-app.log")
        for index in 0..<3 { AppLog.append("line \(index)", to: path) }
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        XCTAssertEqual(attributes[.posixPermissions] as? NSNumber, NSNumber(value: 0o600), "D8: 0o600")
        let text = try String(contentsOfFile: path, encoding: .utf8)
        XCTAssertEqual(text.split(separator: "\n").count, 3)
        XCTAssertTrue(text.contains("line 2"))
    }

    func test_places_embed_the_cli_keys() {
        XCTAssertEqual(Places.keys.count, 80, "laws.PLACES as checked; tests/test_macos_places.py pins this against the CLI")
        XCTAssertTrue(Places.isValid("california"))
        XCTAssertTrue(Places.isValid("oregon"))
        XCTAssertFalse(Places.isValid("atlantis"))
        XCTAssertFalse(Places.isValid(""))
    }

    func test_program_prefers_checkout_then_bundle_then_package() throws {
        let checkout = NSTemporaryDirectory() + "checkout-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: checkout, withIntermediateDirectories: true)
        try "".write(toFile: checkout + "/fuck_data_brokers.py", atomically: true, encoding: .utf8)
        XCTAssertEqual(Config.program(repoPath: checkout, pythonPath: "/usr/bin/python3", bundledLauncher: nil),
                   ["/usr/bin/python3", checkout + "/fuck_data_brokers.py"])
        let bundled = NSTemporaryDirectory() + "bundled-\(UUID().uuidString)"
        try "".write(toFile: bundled, atomically: true, encoding: .utf8)
        XCTAssertEqual(Config.program(repoPath: "", pythonPath: "/usr/bin/python3", bundledLauncher: bundled),
                   ["/usr/bin/python3", bundled])
        XCTAssertEqual(Config.program(repoPath: "", pythonPath: "/usr/bin/python3", bundledLauncher: nil),
                   ["/usr/bin/python3", "-m", "fuck_data_brokers"])
    }

    func test_prerequisites_and_defaults() {
        XCTAssertTrue(YouScreens.mailbox.requiresProfile, "D11: Mailbox refuses before a profile")
        XCTAssertFalse(YouScreens.profile.requiresProfile)
        XCTAssertEqual(LetterScreens.optoutAll.fields.first { $0.id == "answers" }?.def, "", "D12: empty, not S")
        XCTAssertEqual(YouScreens.profile.fields.first { $0.id == "place" }?.kind,
                       .choice(Places.options), "place is a picker over the embedded keys")
    }

    func test_navigation_regroups_every_screen_once() {
        let ids = Catalog.screens.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count, "no screen lost or duplicated by regrouping")
        XCTAssertEqual(Array(ids.prefix(7)),
                   ["setup-profile", "setup-mail", "brokers-import", "letters", "send", "sent", "optout-all"],
                   "Get started, in journey order")
        XCTAssertEqual(Catalog.groups.map(\.name), ["Get started", "Manage requests", "More tools"])
        XCTAssertEqual(Catalog.moreTools.subgroups.map(\.name),
                   ["Your setup", "Broker tools", "Letter helpers", "See & share"])
        XCTAssertEqual(Catalog.screens.count, 35,
                       "35 screens for 33 person-facing commands: setup is four screens (profile, mailbox, simplelogin, language)")
    }
}
