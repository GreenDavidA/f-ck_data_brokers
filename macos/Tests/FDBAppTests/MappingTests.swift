// The mapping's behaviour, asserted where it lives: what each screen pipes, in what order, and when.
// The Python side (tests/test_macos_screens.py) pins the tool's side of the contract — the prompt
// orders and command table these closures were written against. Together the two ends cannot drift
// silently: a change on either side fails a test that names what to update.

import Testing
@testable import FDBApp

@Suite("Mapping")
struct MappingTests {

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

@Test("Letters Pipes The Warning Only While The Tool Would Ask")
    func testLettersPipesTheWarningOnlyWhileTheToolWouldAsk() {
        let screen = LetterScreens.letters
        let asked = screen.build(values([:], ["warning": true]), Facts(warningNeeded: true))
        #expect(asked.argv.first == "letters")
        #expect(answers(asked).first == "y")

        let answered = screen.build(values([:], ["warning": true]), Facts(warningNeeded: false))
        #expect(answered.stdin == nil, "the tool does not ask once the warning is answered; piping y anyway would feed the next prompt")

        let refused = screen.build(values([:], ["warning": false]), Facts(warningNeeded: true))
        #expect(answers(refused).first == "n")

        let phone = screen.build(values(["myPhone": "+852 123"], ["warning": true, "myNumber": true]), Facts(warningNeeded: true))
        #expect(answers(phone) == ["y", "+852 123"], "the warning comes first, then the number the tool asks for")
        #expect(phone.argv.contains("--my-number"))

        let noPhone = screen.build(values([:], ["myNumber": false]), Facts(warningNeeded: false))
        #expect(noPhone.stdin == nil)
    }

@Test("Letters Kind Filter Defaults To Any Kind")
    func testLettersKindFilterDefaultsToAnyKind() {
        let screen = LetterScreens.letters
        let any = screen.build(values(["limit": "20", "type": "people-search"], ["kindEnabled": false]), Facts())
        #expect(!(any.argv.contains("--type")), "“Any kind of company” is the default: every kind, no --type")
        let only = screen.build(values(["limit": "20", "type": "people-search"], ["kindEnabled": true]), Facts())
        #expect(Array(only.argv.suffix(2)) == ["--type", "people-search"])
        #expect(screen.check(values(["limit": "20"], ["kindEnabled": true])) != nil, "“Only one kind of company” with no kind picked is refused on tap")
        #expect(screen.check(values(["limit": "20"], ["kindEnabled": false])) == nil)
    }

@Test("Letters Limit Is A Stepper From 1 To 20")
    func testLettersLimitIsAStepperFrom1To20() {
        #expect(LetterLimit.range == 1...20)
        #expect(LetterLimit.clamped("20") == 20)
        #expect(LetterLimit.clamped("1") == 1)
        #expect(LetterLimit.clamped("0") == 1)
        #expect(LetterLimit.clamped("21") == 20)
        #expect(LetterLimit.clamped("many") == 20, "unparseable falls back to the field default")
        #expect(LetterLimit.clamped("") == 20)
        let screen = LetterScreens.letters
        #expect(screen.check(values(["limit": "0"], [:])) != nil)
        #expect(screen.check(values(["limit": "21"], [:])) != nil)
        #expect(screen.check(values(["limit": "many"], [:])) != nil)
        #expect(screen.check(values(["limit": "1"], [:])) == nil)
    }

@Test("Letters Everything Needs A Name To Match")
    func testLettersEverythingNeedsANameToMatch() {
        let screen = LetterScreens.letters
        let unnamed = screen.build(values(["limit": "5"], ["everything": true]), Facts())
        #expect(!(unnamed.argv.contains("--everything")), "--everything is for a platform named with --match only")
        let named = screen.build(values(["limit": "5", "match": "Example"], ["everything": true]), Facts())
        #expect(named.argv.contains("--everything"))
        #expect(named.argv.contains("--match"))
    }

@Test("Send Limit Is The Shared Stepper Range")
    func testSendLimitIsTheSharedStepperRange() {
        let screen = LetterScreens.send
        #expect(screen.build(values(["limit": "7"]), Facts()).argv == ["send", "--limit", "7"])
        #expect(screen.check(values(["limit": "0"])) != nil, "the stepper never pipes 0")
        #expect(screen.check(values(["limit": "21"])) != nil)
        #expect(screen.check(values(["limit": "many"])) != nil)
        #expect(screen.check(values(["limit": "1"])) == nil)
        #expect(screen.check(values(["limit": "20"])) == nil)
    }

@Test("Kind Headers Are Humanized Codes")
    func testKindHeadersAreHumanizedCodes() {
        #expect(BrokerKinds.header(for: "phone-company") == "Phone company")
        #expect(BrokerKinds.header(for: "people-search") == "People search")
        #expect(BrokerKinds.header(for: "public-records") == "Public records")
        #expect(BrokerKinds.header(for: "unsorted") == "Unsorted")
        #expect(BrokerKinds.description(for: "phone-company") == "phone carriers")
    }

@Test("Letters Phone Page Only For Hong Kong And Taiwan")
    func testLettersPhonePageOnlyForHongKongAndTaiwan() {
        #expect(LettersPages.pages(place: "hong_kong") == [.count, .filters, .phone])
        #expect(LettersPages.pages(place: "taiwan") == [.count, .filters, .phone])
        #expect(LettersPages.pages(place: "uk") == [.count, .filters])
        #expect(LettersPages.pages(place: "") == [.count, .filters])
        #expect(LettersPages.phonePrefix(place: "hong_kong") == "+852")
        #expect(LettersPages.phonePrefix(place: "taiwan") == "+886")
    }

@Test("Letters Next Refusal Only On The Count Page")
    func testLettersNextRefusalOnlyOnTheCountPage() {
        #expect(LettersValidation.nextRefusal(page: .count,
                                                     text: ["limit": "many"], toggles: [:]) == "How many letters must be between 1 and 20.")
        #expect(LettersValidation.nextRefusal(page: .count,
                                                     text: ["limit": "0"], toggles: [:]) == "How many letters must be between 1 and 20.")
        #expect(LettersValidation.nextRefusal(page: .count,
                                                     text: ["limit": "21"], toggles: [:]) == "How many letters must be between 1 and 20.")
        #expect(LettersValidation.nextRefusal(page: .count,
                                                     text: ["limit": "20"], toggles: ["kindEnabled": true]) == "Pick a kind, or choose “Any kind of company”.")
        #expect(LettersValidation.nextRefusal(page: .count,
                                                   text: ["limit": "20"], toggles: ["kindEnabled": false]) == nil)
        #expect(LettersValidation.nextRefusal(page: .filters,
                                                   text: ["limit": "many"], toggles: ["kindEnabled": true]) == nil)
    }

@Test("Reply Ends The Paste With A Lone Dot")
    func testReplyEndsThePasteWithALoneDot() {
        let screen = ReplyScreens.reply
        let known = screen.build(values(["paste": "Dear Sir,\nremove me.\n", "ref": "req-1a2b3c4d"]), Facts())
        #expect(known.stdin!.hasSuffix(".\n"), "the tool reads until a line containing only a dot")
        #expect(known.stdin!.contains("remove me.\n.\n"))
        #expect(known.argv == ["reply", "req-1a2b3c4d"])

        let unknown = screen.build(values(["paste": "we received your request", "refIfMissing": "req-9f8e7d6c"]), Facts())
        #expect(unknown.stdin!.hasSuffix("\n.\nreq-9f8e7d6c\n"), "the reference is offered only after the dot, where the tool asks")

        let fromFile = screen.build(values(["file": "/tmp/reply.txt", "ref": "req-1a2b3c4d"]), Facts())
        #expect(fromFile.stdin == nil, "a file is read by the tool; nothing is piped")
        #expect(fromFile.argv == ["reply", "req-1a2b3c4d", "/tmp/reply.txt"])
    }

@Test("Setup Profile Asks Reply Only Only With A Second Address")
    func testSetupProfileAsksReplyOnlyOnlyWithASecondAddress() {
        let screen = YouScreens.profile
        let alone = screen.build(values(["name": "Avery Exampleton", "email": "avery@example.com",
                                         "alias_domain": "optout.example.com", "own_domain": "example.com",
                                         "place": "oregon"]), Facts())
        #expect(answers(alone) == ["Avery Exampleton", "avery@example.com", "", "optout.example.com", "example.com", "", "", "", "oregon"], "name, email, email2, alias, own domain, country, city, region, place — no reply_only answer without a second address")

        let pair = screen.build(values(["name": "Avery Exampleton", "email": "avery@example.com",
                                        "email2": "avery2@example.com"], ["reply_only": true]), Facts())
        #expect(answers(pair) == ["Avery Exampleton", "avery@example.com", "avery2@example.com", "y", "", "", "", "", "", ""])

        // A dash clears the saved second address, so the tool asks no
        // reply_only question for it: no extra answer may be piped.
        let cleared = screen.build(values(["name": "Avery Exampleton", "email": "avery@example.com",
                                           "email2": "-", "alias_domain": "-", "own_domain": "-",
                                           "country": "United States", "city": "Salem", "region": "Oregon",
                                           "place": "oregon"], ["reply_only": true]), Facts())
        #expect(answers(cleared) == ["Avery Exampleton", "avery@example.com", "-", "-", "-", "United States", "Salem", "Oregon", "oregon"])
    }

@Test("Mailbox Pipes What Each Provider Asks")
    func testMailboxPipesWhatEachProviderAsks() {
        let screen = YouScreens.mailbox
        let clear = screen.build(values(["provider": "clear"]), Facts())
        #expect(clear.argv == ["setup", "--mail", "clear"])
        #expect(clear.stdin == nil)

        let smtp = screen.build(values(["provider": "smtp", "smtp_server": "smtp.mail.me.com:587", "smtp_password": "pw1"],
                                       ["save_smtp": true, "save_imap": true]), Facts())
        #expect(smtp.argv == ["setup", "--mail", "smtp", "--remember"])
        #expect(answers(smtp).count == 9, "server, security, user; server, security, user; CA; then the two passwords")
        #expect(answers(smtp).first == "smtp.mail.me.com:587")

        let graph = screen.build(values(["provider": "graph", "oauth_id": "client-1", "tenant": "common"]), Facts())
        #expect(answers(graph) == ["client-1", "common"])

        let gmail = screen.build(values(["provider": "gmail", "oauth_id": "client-1"]), Facts())
        #expect(answers(gmail) == ["client-1"], "gmail has no tenant question")

        // Saving passwords needs the SMTP password for bridge too, not
        // just smtp: the CLI asks for both under --remember either way,
        // SMTP first — so either page's checkbox needs it entered.
        let bridgeServers = ["provider": "bridge", "smtp_server": "127.0.0.1:1025", "imap_server": "127.0.0.1:1143"]
        #expect(screen.check(values(bridgeServers, ["save_smtp": true])) != nil)
        #expect(screen.check(values(bridgeServers, ["save_imap": true])) != nil)
        #expect(screen.check(values(bridgeServers.merging(["smtp_password": "pw1"]) { _, new in new }, ["save_imap": true])) == nil)
        #expect(screen.check(values(bridgeServers)) == nil, "without saving, no password is asked")
        #expect(screen.check(values(["provider": "smtp", "smtp_server": "smtp.mail.me.com:587"])) == "Give the IMAP server.")
        #expect(screen.check(values(["provider": "smtp", "imap_server": "imap.mail.me.com:993"])) == "Give the SMTP server.")
        #expect(screen.check(values(["provider": "smtp", "smtp_server": "smtp.mail.me.com:587", "imap_server": "imap.mail.me.com:993"])) == nil)
        #expect(screen.fields.first { $0.id == "smtp_server" }?.required == true)
        #expect(screen.fields.first { $0.id == "imap_server" }?.required == true)
        #expect(screen.fields.first { $0.id == "save_smtp" }?.label == "Save SMTP password in the system password manager")
        #expect(screen.fields.first { $0.id == "save_imap" }?.label == "Save IMAP password in the system password manager")

        // The provider decides which fields are asked for, and the
        // Microsoft tenant only appears for graph.
        func ids(_ provider: String, _ toggles: [String: Bool] = [:]) -> [String] {
            YouScreens.visibleFields(screen.fields, provider: provider, toggles: toggles).map(\.id)
        }
        #expect(ids("smtp").contains("smtp_server") && ids("smtp").contains("imap_user"))
        #expect(!(ids("smtp").contains("oauth_id")), "server providers never ask for a client ID")
        #expect(ids("smtp").contains("smtp_password"), "the password box always shows on the server pages")
        #expect(ids("smtp").contains("imap_password"))
        #expect(ids("bridge").contains("smtp_password"), "bridge asks for passwords like smtp")
        #expect(!(ids("graph").contains("smtp_password")), "OAuth providers have no password boxes")
        #expect(ids("graph").contains("oauth_id") && ids("graph").contains("tenant"))
        #expect(!(ids("graph").contains("smtp_server")))
        #expect(ids("gmail").contains("oauth_id") && !ids("gmail").contains("tenant"), "tenant is Microsoft-only")
        #expect(ids("clear") == ["provider"], "clear asks for nothing else")

        // One email address leads the form, then the provider it
        // identifies; the "Other" email box appears only when Other is
        // picked, and the usernames follow the address.
        func index(_ id: String) -> Int { screen.fields.firstIndex { $0.id == id }! }
        #expect(index("mailbox_address") < index("provider"))
        #expect(index("provider") < index("smtp_user"))
        #expect(index("smtp_user") < index("smtp_server"))
        #expect(index("imap_user") < index("imap_server"))
        func idsWithText(_ provider: String, _ text: [String: String]) -> [String] {
            YouScreens.visibleFields(screen.fields, provider: provider, toggles: [:], text: text).map(\.id)
        }
        #expect(!(idsWithText("smtp", ["mailbox_address": "avery@example.com"]).contains("mailbox_other_email")))
        #expect(idsWithText("smtp", ["mailbox_address": MailServers.otherSentinel]).contains("mailbox_other_email"))
        #expect(idsWithText("graph", ["mailbox_address": MailServers.otherSentinel]).contains("mailbox_other_email"), "the Other box shows for the OAuth providers too")
        #expect(!(idsWithText("clear", ["mailbox_address": MailServers.otherSentinel]).contains("mailbox_address")), "clear asks for nothing but the provider")
        #expect(screen.check(values(["provider": "smtp", "mailbox_address": MailServers.otherSentinel,
                                        "smtp_server": "smtp.mail.me.com:587", "imap_server": "imap.mail.me.com:993"])) == "Give the email address for Other.")
        #expect(screen.check(values(["provider": "smtp", "mailbox_address": MailServers.otherSentinel,
                                      "mailbox_other_email": "avery@example.com",
                                      "smtp_server": "smtp.mail.me.com:587", "imap_server": "imap.mail.me.com:993"])) == nil)
        #expect(MailServers.addressOptions(emails: ["a@example.com", "b@example.com"]) == ["a@example.com", "b@example.com", MailServers.otherSentinel], "entered addresses first, top one first, then Other")
        // The provider is identified from the domain, as a suggestion.
        // Only addresses the repository scan allows (upstream's own
        // allowlist): gmail and hotmail exercise the switch, example.com
        // the default. The other domains are exact-match arms of the same
        // switch, covered by inspection.
        #expect(MailServers.identifiedProvider(for: "avery@gmail.com") == "gmail")
        #expect(MailServers.identifiedProvider(for: "avery@hotmail.com") == "graph")
        #expect(MailServers.identifiedProvider(for: "avery@example.com") == "smtp")
    }

@Test("Telecom Pipes The Number Only When The Tool Would Ask")
    func testTelecomPipesTheNumberOnlyWhenTheToolWouldAsk() {
        let screen = BrokerScreens.telecom
        let named = screen.build(values(["text": "Bell"]), Facts())
        #expect(answers(named) == [""], "the tool asks for the number; a blank line leaves it out")

        let withNumber = screen.build(values(["text": "Bell", "phone": "+1 555 0199"]), Facts())
        #expect(withNumber.stdin == nil, "--phone answers the question before it is asked")
        #expect(withNumber.argv.contains("--phone"))

        let listed = screen.build(values(), Facts())
        #expect(listed.stdin == nil, "no carrier named: the tool lists them and asks nothing")

        let dropped = screen.build(values(["text": "Bell"], ["drop": true]), Facts())
        #expect(dropped.stdin == nil)
    }

@Test("Sent Refs And The Blank Template Build As The Tool Expects")
    func testSentRefsAndTheBlankTemplateBuildAsTheToolExpects() {
        let sent = LetterScreens.recordSent.build(values(["refs": "req-1a2b3c4d req-9f8e7d6c"]), Facts())
        #expect(sent.argv == ["sent", "req-1a2b3c4d", "req-9f8e7d6c"])

        let template = LetterScreens.blankOptout.build(values(["region": "cn", "lang": "", "kind": "removal"]), Facts())
        #expect(template.argv == ["optout", "cn", "--kind", "removal"], "a blank language takes the tool's default, so the flag is left out")
    }

@Test("Checks Refuse What The Tool Would Reject")
    func testChecksRefuseWhatTheToolWouldReject() {
        #expect(BrokerScreens.add.check(values(["name": "Someone", "email": "not-an-address"])) != nil)
        #expect(BrokerScreens.add.check(values(["name": "Someone", "email": "someone@example.com"])) == nil)
        #expect(LetterScreens.letters.check(values(["limit": "many"])) != nil)
        #expect(LetterScreens.letters.check(values(["limit": "20"])) == nil)
        #expect(ReplyScreens.reply.check(values()) != nil)
        #expect(LetterScreens.recordSent.check(values()) != nil)
        #expect(SeeScreens.list.check(values(["theirsRef": "req-1a2b3c4d"])) != nil, "Theirs needs both halves")
    }

@Test("Run Lines Helper")
    func testRunLinesHelper() {
        #expect(Run.lines([]) == nil)
        #expect(Run.lines([""]) == "\n", "a blank answer is a line of its own: it accepts the tool's default")
        #expect(Run.lines(["a", ""]) == "a\n\n")
    }

@Test("Every Screen Builds A Command And Ids Are Unique")
    func testEveryScreenBuildsACommandAndIdsAreUnique() {
        var ids = Set<String>()
        for screen in Catalog.screens {
            #expect(ids.insert(screen.id).inserted, "duplicate screen id \(screen.id)")
            #expect(!(screen.title.isEmpty), "empty title for \(screen.id)")
            #expect(!(screen.blurb.isEmpty), "empty blurb for \(screen.id)")
            let run = screen.build(Values(), Facts())
            #expect(!(run.argv.isEmpty), "empty argv for \(screen.id)")
            #expect(!(run.argv[0].isEmpty), "empty argv[0] for \(screen.id)")
            #expect(!(run.argv[0].hasPrefix("-")), "\(screen.id) starts its argv with a flag")
        }
    }
}
