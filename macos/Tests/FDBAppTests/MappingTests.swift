// The mapping's behaviour, asserted where it lives: what each screen pipes, in what order, and when.
// The Python side (tests/test_macos_screens.py) pins the tool's side of the contract — the prompt
// orders and command table these closures were written against. Together the two ends cannot drift
// silently: a change on either side fails a test that names what to update.

import XCTest
@testable import FDBApp

final class MappingTests: XCTestCase {

    /// The answer lines a run would pipe, without the empty piece the final newline leaves.
    private func answers(_ run: Run) -> [String] {
        guard let stdin = run.stdin else { return [] }
        var parts = stdin.components(separatedBy: "\n")
        if parts.last == "" { parts.removeLast() }
        return parts
    }

    private func values(_ text: [String: String] = [:], _ toggles: [String: Bool] = [:]) -> Values {
        Values(text: text, toggles: toggles)
    }

    func test_letters_pipes_the_warning_only_while_the_tool_would_ask() {
        let screen = LetterScreens.letters
        let asked = screen.build(values([:], ["warning": true]), Facts(warningNeeded: true))
        XCTAssertEqual(asked.argv.first, "letters")
        XCTAssertEqual(answers(asked).first, "y")

        let answered = screen.build(values([:], ["warning": true]), Facts(warningNeeded: false))
        XCTAssertNil(answered.stdin, "the tool does not ask once the warning is answered; piping y anyway would feed the next prompt")

        let refused = screen.build(values([:], ["warning": false]), Facts(warningNeeded: true))
        XCTAssertEqual(answers(refused).first, "n")

        let phone = screen.build(values(["myPhone": "+852 123"], ["warning": true, "myNumber": true]), Facts(warningNeeded: true))
        XCTAssertEqual(answers(phone), ["y", "+852 123"], "the warning comes first, then the number the tool asks for")
        XCTAssertTrue(phone.argv.contains("--my-number"))

        let noPhone = screen.build(values([:], ["myNumber": false]), Facts(warningNeeded: false))
        XCTAssertNil(noPhone.stdin)
    }

    func test_letters_kind_filter_defaults_to_any_kind() {
        let screen = LetterScreens.letters
        let any = screen.build(values(["limit": "20", "type": "people-search"], ["kindEnabled": false]), Facts())
        XCTAssertFalse(any.argv.contains("--type"), "“Any kind of company” is the default: every kind, no --type")
        let only = screen.build(values(["limit": "20", "type": "people-search"], ["kindEnabled": true]), Facts())
        XCTAssertEqual(Array(only.argv.suffix(2)), ["--type", "people-search"])
        XCTAssertNotNil(screen.check(values(["limit": "20"], ["kindEnabled": true])),
                        "“Only one kind of company” with no kind picked is refused on tap")
        XCTAssertNil(screen.check(values(["limit": "20"], ["kindEnabled": false])))
    }

    func test_letters_limit_is_a_stepper_from_1_to_20() {
        XCTAssertEqual(LetterLimit.range, 1...20)
        XCTAssertEqual(LetterLimit.clamped("20"), 20)
        XCTAssertEqual(LetterLimit.clamped("1"), 1)
        XCTAssertEqual(LetterLimit.clamped("0"), 1)
        XCTAssertEqual(LetterLimit.clamped("21"), 20)
        XCTAssertEqual(LetterLimit.clamped("many"), 20, "unparseable falls back to the field default")
        XCTAssertEqual(LetterLimit.clamped(""), 20)
        let screen = LetterScreens.letters
        XCTAssertNotNil(screen.check(values(["limit": "0"], [:])))
        XCTAssertNotNil(screen.check(values(["limit": "21"], [:])))
        XCTAssertNotNil(screen.check(values(["limit": "many"], [:])))
        XCTAssertNil(screen.check(values(["limit": "1"], [:])))
    }

    func test_letters_everything_needs_a_name_to_match() {
        let screen = LetterScreens.letters
        let unnamed = screen.build(values(["limit": "5"], ["everything": true]), Facts())
        XCTAssertFalse(unnamed.argv.contains("--everything"),
                       "--everything is for a platform named with --match only")
        let named = screen.build(values(["limit": "5", "match": "Example"], ["everything": true]), Facts())
        XCTAssertTrue(named.argv.contains("--everything"))
        XCTAssertTrue(named.argv.contains("--match"))
    }

    func test_send_limit_is_the_shared_stepper_range() {
        let screen = LetterScreens.send
        XCTAssertEqual(screen.build(values(["limit": "7"]), Facts()).argv, ["send", "--limit", "7"])
        XCTAssertNotNil(screen.check(values(["limit": "0"])), "the stepper never pipes 0")
        XCTAssertNotNil(screen.check(values(["limit": "21"])))
        XCTAssertNotNil(screen.check(values(["limit": "many"])))
        XCTAssertNil(screen.check(values(["limit": "1"])))
        XCTAssertNil(screen.check(values(["limit": "20"])))
    }

    func test_kind_headers_are_humanized_codes() {
        XCTAssertEqual(BrokerKinds.header(for: "phone-company"), "Phone company")
        XCTAssertEqual(BrokerKinds.header(for: "people-search"), "People search")
        XCTAssertEqual(BrokerKinds.header(for: "public-records"), "Public records")
        XCTAssertEqual(BrokerKinds.header(for: "unsorted"), "Unsorted")
        XCTAssertEqual(BrokerKinds.description(for: "phone-company"), "phone carriers")
    }

    func test_letters_phone_page_only_for_hong_kong_and_taiwan() {
        XCTAssertEqual(LettersPages.pages(place: "hong_kong"), [.count, .filters, .phone])
        XCTAssertEqual(LettersPages.pages(place: "taiwan"), [.count, .filters, .phone])
        XCTAssertEqual(LettersPages.pages(place: "uk"), [.count, .filters])
        XCTAssertEqual(LettersPages.pages(place: ""), [.count, .filters])
        XCTAssertEqual(LettersPages.phonePrefix(place: "hong_kong"), "+852")
        XCTAssertEqual(LettersPages.phonePrefix(place: "taiwan"), "+886")
    }

    func test_letters_next_refusal_only_on_the_count_page() {
        XCTAssertEqual(LettersValidation.nextRefusal(page: .count,
                                                     text: ["limit": "many"], toggles: [:]),
                       "How many letters must be between 1 and 20.")
        XCTAssertEqual(LettersValidation.nextRefusal(page: .count,
                                                     text: ["limit": "0"], toggles: [:]),
                       "How many letters must be between 1 and 20.")
        XCTAssertEqual(LettersValidation.nextRefusal(page: .count,
                                                     text: ["limit": "21"], toggles: [:]),
                       "How many letters must be between 1 and 20.")
        XCTAssertEqual(LettersValidation.nextRefusal(page: .count,
                                                     text: ["limit": "20"], toggles: ["kindEnabled": true]),
                       "Pick a kind, or choose “Any kind of company”.")
        XCTAssertNil(LettersValidation.nextRefusal(page: .count,
                                                   text: ["limit": "20"], toggles: ["kindEnabled": false]))
        XCTAssertNil(LettersValidation.nextRefusal(page: .filters,
                                                   text: ["limit": "many"], toggles: ["kindEnabled": true]))
    }

    func test_reply_ends_the_paste_with_a_lone_dot() {
        let screen = ReplyScreens.reply
        let known = screen.build(values(["paste": "Dear Sir,\nremove me.\n", "ref": "req-1a2b3c4d"]), Facts())
        XCTAssertTrue(known.stdin!.hasSuffix(".\n"), "the tool reads until a line containing only a dot")
        XCTAssertTrue(known.stdin!.contains("remove me.\n.\n"))
        XCTAssertEqual(known.argv, ["reply", "req-1a2b3c4d"])

        let unknown = screen.build(values(["paste": "we received your request", "refIfMissing": "req-9f8e7d6c"]), Facts())
        XCTAssertTrue(unknown.stdin!.hasSuffix("\n.\nreq-9f8e7d6c\n"), "the reference is offered only after the dot, where the tool asks")

        let fromFile = screen.build(values(["file": "/tmp/reply.txt", "ref": "req-1a2b3c4d"]), Facts())
        XCTAssertNil(fromFile.stdin, "a file is read by the tool; nothing is piped")
        XCTAssertEqual(fromFile.argv, ["reply", "req-1a2b3c4d", "/tmp/reply.txt"])
    }

    func test_setup_profile_asks_reply_only_only_with_a_second_address() {
        let screen = YouScreens.profile
        let alone = screen.build(values(["name": "Avery Exampleton", "email": "avery@example.com",
                                         "alias_domain": "optout.example.com", "own_domain": "example.com",
                                         "place": "oregon"]), Facts())
        XCTAssertEqual(answers(alone), ["Avery Exampleton", "avery@example.com", "", "optout.example.com", "example.com", "", "", "", "oregon"],
                       "name, email, email2, alias, own domain, country, city, region, place — no reply_only answer without a second address")

        let pair = screen.build(values(["name": "Avery Exampleton", "email": "avery@example.com",
                                        "email2": "avery2@example.com"], ["reply_only": true]), Facts())
        XCTAssertEqual(answers(pair), ["Avery Exampleton", "avery@example.com", "avery2@example.com", "y", "", "", "", "", "", ""])
    }

    func test_mailbox_pipes_what_each_provider_asks() {
        let screen = YouScreens.mailbox
        let clear = screen.build(values(["provider": "clear"]), Facts())
        XCTAssertEqual(clear.argv, ["setup", "--mail", "clear"])
        XCTAssertNil(clear.stdin)

        let smtp = screen.build(values(["provider": "smtp", "smtp_server": "smtp.mail.me.com:587", "smtp_password": "pw1"],
                                       ["save_smtp": true, "save_imap": true]), Facts())
        XCTAssertEqual(smtp.argv, ["setup", "--mail", "smtp", "--remember"])
        XCTAssertEqual(answers(smtp).count, 9, "server, security, user; server, security, user; CA; then the two passwords")
        XCTAssertEqual(answers(smtp).first, "smtp.mail.me.com:587")

        let graph = screen.build(values(["provider": "graph", "oauth_id": "client-1", "tenant": "common"]), Facts())
        XCTAssertEqual(answers(graph), ["client-1", "common"])

        let gmail = screen.build(values(["provider": "gmail", "oauth_id": "client-1"]), Facts())
        XCTAssertEqual(answers(gmail), ["client-1"], "gmail has no tenant question")

        // Saving passwords needs the SMTP password for bridge too, not
        // just smtp: the CLI asks for both under --remember either way,
        // SMTP first — so either page's checkbox needs it entered.
        let bridgeServers = ["provider": "bridge", "smtp_server": "127.0.0.1:1025", "imap_server": "127.0.0.1:1143"]
        XCTAssertNotNil(screen.check(values(bridgeServers, ["save_smtp": true])))
        XCTAssertNotNil(screen.check(values(bridgeServers, ["save_imap": true])))
        XCTAssertNil(screen.check(values(bridgeServers.merging(["smtp_password": "pw1"]) { _, new in new }, ["save_imap": true])))
        XCTAssertNil(screen.check(values(bridgeServers)), "without saving, no password is asked")
        XCTAssertEqual(screen.check(values(["provider": "smtp", "smtp_server": "smtp.mail.me.com:587"])), "Give the IMAP server.")
        XCTAssertEqual(screen.check(values(["provider": "smtp", "imap_server": "imap.mail.me.com:993"])), "Give the SMTP server.")
        XCTAssertNil(screen.check(values(["provider": "smtp", "smtp_server": "smtp.mail.me.com:587", "imap_server": "imap.mail.me.com:993"])))
        XCTAssertTrue(screen.fields.first { $0.id == "smtp_server" }?.required == true)
        XCTAssertTrue(screen.fields.first { $0.id == "imap_server" }?.required == true)
        XCTAssertEqual(screen.fields.first { $0.id == "save_smtp" }?.label,
                       "Save SMTP password in the system password manager")
        XCTAssertEqual(screen.fields.first { $0.id == "save_imap" }?.label,
                       "Save IMAP password in the system password manager")

        // The provider decides which fields are asked for, and the
        // Microsoft tenant only appears for graph.
        func ids(_ provider: String, _ toggles: [String: Bool] = [:]) -> [String] {
            YouScreens.visibleFields(screen.fields, provider: provider, toggles: toggles).map(\.id)
        }
        XCTAssertTrue(ids("smtp").contains("smtp_server") && ids("smtp").contains("imap_user"))
        XCTAssertFalse(ids("smtp").contains("oauth_id"), "server providers never ask for a client ID")
        XCTAssertTrue(ids("smtp").contains("smtp_password"), "the password box always shows on the server pages")
        XCTAssertTrue(ids("smtp").contains("imap_password"))
        XCTAssertTrue(ids("bridge").contains("smtp_password"), "bridge asks for passwords like smtp")
        XCTAssertFalse(ids("graph").contains("smtp_password"), "OAuth providers have no password boxes")
        XCTAssertTrue(ids("graph").contains("oauth_id") && ids("graph").contains("tenant"))
        XCTAssertFalse(ids("graph").contains("smtp_server"))
        XCTAssertTrue(ids("gmail").contains("oauth_id") && !ids("gmail").contains("tenant"),
                      "tenant is Microsoft-only")
        XCTAssertEqual(ids("clear"), ["provider"], "clear asks for nothing else")

        // One email address leads the form, then the provider it
        // identifies; the "Other" email box appears only when Other is
        // picked, and the usernames follow the address.
        func index(_ id: String) -> Int { screen.fields.firstIndex { $0.id == id }! }
        XCTAssertLessThan(index("mailbox_address"), index("provider"))
        XCTAssertLessThan(index("provider"), index("smtp_user"))
        XCTAssertLessThan(index("smtp_user"), index("smtp_server"))
        XCTAssertLessThan(index("imap_user"), index("imap_server"))
        func idsWithText(_ provider: String, _ text: [String: String]) -> [String] {
            YouScreens.visibleFields(screen.fields, provider: provider, toggles: [:], text: text).map(\.id)
        }
        XCTAssertFalse(idsWithText("smtp", ["mailbox_address": "avery@example.com"]).contains("mailbox_other_email"))
        XCTAssertTrue(idsWithText("smtp", ["mailbox_address": MailServers.otherSentinel]).contains("mailbox_other_email"))
        XCTAssertTrue(idsWithText("graph", ["mailbox_address": MailServers.otherSentinel]).contains("mailbox_other_email"),
                      "the Other box shows for the OAuth providers too")
        XCTAssertFalse(idsWithText("clear", ["mailbox_address": MailServers.otherSentinel]).contains("mailbox_address"),
                       "clear asks for nothing but the provider")
        XCTAssertEqual(screen.check(values(["provider": "smtp", "mailbox_address": MailServers.otherSentinel,
                                        "smtp_server": "smtp.mail.me.com:587", "imap_server": "imap.mail.me.com:993"])),
                       "Give the email address for Other.")
        XCTAssertNil(screen.check(values(["provider": "smtp", "mailbox_address": MailServers.otherSentinel,
                                      "mailbox_other_email": "avery@example.com",
                                      "smtp_server": "smtp.mail.me.com:587", "imap_server": "imap.mail.me.com:993"])))
        XCTAssertEqual(MailServers.addressOptions(emails: ["a@example.com", "b@example.com"]),
                       ["a@example.com", "b@example.com", MailServers.otherSentinel],
                       "entered addresses first, top one first, then Other")
        // The provider is identified from the domain, as a suggestion.
        // Only addresses the repository scan allows (upstream's own
        // allowlist): gmail and hotmail exercise the switch, example.com
        // the default. The other domains are exact-match arms of the same
        // switch, covered by inspection.
        XCTAssertEqual(MailServers.identifiedProvider(for: "avery@gmail.com"), "gmail")
        XCTAssertEqual(MailServers.identifiedProvider(for: "avery@hotmail.com"), "graph")
        XCTAssertEqual(MailServers.identifiedProvider(for: "avery@example.com"), "smtp")
    }

    func test_telecom_pipes_the_number_only_when_the_tool_would_ask() {
        let screen = BrokerScreens.telecom
        let named = screen.build(values(["text": "Bell"]), Facts())
        XCTAssertEqual(answers(named), [""], "the tool asks for the number; a blank line leaves it out")

        let withNumber = screen.build(values(["text": "Bell", "phone": "+1 555 0199"]), Facts())
        XCTAssertNil(withNumber.stdin, "--phone answers the question before it is asked")
        XCTAssertTrue(withNumber.argv.contains("--phone"))

        let listed = screen.build(values(), Facts())
        XCTAssertNil(listed.stdin, "no carrier named: the tool lists them and asks nothing")

        let dropped = screen.build(values(["text": "Bell"], ["drop": true]), Facts())
        XCTAssertNil(dropped.stdin)
    }

    func test_sent_refs_and_the_blank_template_build_as_the_tool_expects() {
        let sent = LetterScreens.recordSent.build(values(["refs": "req-1a2b3c4d req-9f8e7d6c"]), Facts())
        XCTAssertEqual(sent.argv, ["sent", "req-1a2b3c4d", "req-9f8e7d6c"])

        let template = LetterScreens.blankOptout.build(values(["region": "cn", "lang": "", "kind": "removal"]), Facts())
        XCTAssertEqual(template.argv, ["optout", "cn", "--kind", "removal"], "a blank language takes the tool's default, so the flag is left out")
    }

    func test_checks_refuse_what_the_tool_would_reject() {
        XCTAssertNotNil(BrokerScreens.add.check(values(["name": "Someone", "email": "not-an-address"])))
        XCTAssertNil(BrokerScreens.add.check(values(["name": "Someone", "email": "someone@example.com"])))
        XCTAssertNotNil(LetterScreens.letters.check(values(["limit": "many"])))
        XCTAssertNil(LetterScreens.letters.check(values(["limit": "20"])))
        XCTAssertNotNil(ReplyScreens.reply.check(values()))
        XCTAssertNotNil(LetterScreens.recordSent.check(values()))
        XCTAssertNotNil(SeeScreens.list.check(values(["theirsRef": "req-1a2b3c4d"])), "Theirs needs both halves")
    }

    func test_run_lines_helper() {
        XCTAssertNil(Run.lines([]))
        XCTAssertEqual(Run.lines([""]), "\n", "a blank answer is a line of its own: it accepts the tool's default")
        XCTAssertEqual(Run.lines(["a", ""]), "a\n\n")
    }

    func test_every_screen_builds_a_command_and_ids_are_unique() {
        var ids = Set<String>()
        for screen in Catalog.screens {
            XCTAssertTrue(ids.insert(screen.id).inserted, "duplicate screen id " + screen.id)
            XCTAssertFalse(screen.title.isEmpty, screen.id)
            XCTAssertFalse(screen.blurb.isEmpty, screen.id)
            let run = screen.build(Values(), Facts())
            XCTAssertFalse(run.argv.isEmpty, screen.id)
            XCTAssertFalse(run.argv[0].isEmpty, screen.id)
            XCTAssertFalse(run.argv[0].hasPrefix("-"), screen.id + " starts its argv with a flag")
        }
    }
}
