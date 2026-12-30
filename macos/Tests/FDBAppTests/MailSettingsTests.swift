// SavedMailSettings decoding: the mailbox form's restore path. The
// shape is mailsettings.save() / cloudmail.configure() in the CLI.

import XCTest
@testable import FDBApp

final class MailSettingsTests: XCTestCase {
    private func load(_ json: String) -> SavedMailSettings? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("mail-\(UUID().uuidString).json")
        try! json.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        return SavedMailSettings.load(fromPath: url.path)
    }

    func test_smtp_settings_decode() {
        let saved = load("""
        {"email": "avery@example.com", "transport": "smtp", "remember": true,
         "SMTP": {"server": "smtp.example.com:587", "security": "starttls", "user": "avery@example.com"},
         "IMAP": {"server": "imap.example.com:993", "security": "ssl", "user": "avery@example.com"},
         "ca": "/home/avery/ca.pem"}
        """)
        XCTAssertEqual(saved?.provider, "smtp")
        XCTAssertEqual(saved?.smtpServer, "smtp.example.com:587")
        XCTAssertEqual(saved?.smtpSecurity, "starttls")
        XCTAssertEqual(saved?.imapServer, "imap.example.com:993")
        XCTAssertEqual(saved?.imapUser, "avery@example.com")
        XCTAssertEqual(saved?.ca, "/home/avery/ca.pem")
        XCTAssertTrue(saved?.remember ?? false)
    }

    func test_graph_settings_decode() {
        let saved = load("""
        {"email": "avery@example.com", "transport": "graph",
         "client_id": "client-1", "tenant": "contoso.com"}
        """)
        XCTAssertEqual(saved?.provider, "graph")
        XCTAssertEqual(saved?.clientID, "client-1")
        XCTAssertEqual(saved?.tenant, "contoso.com")
        XCTAssertFalse(saved?.remember ?? true)
    }

    func test_unusable_files_yield_nil() {
        XCTAssertNil(load("not json"))
        XCTAssertNil(load("""
        {"email": "avery@example.com", "transport": "carrier-pigeon"}
        """))
        XCTAssertNil(load("""
        {"email": "avery@example.com", "transport": "smtp"}
        """), "smtp settings without SMTP/IMAP blocks are not restorable")
        XCTAssertNil(load("""
        {"transport": "gmail", "client_id": "client-1"}
        """), "no email: the CLI refuses the file outright")
    }
}
