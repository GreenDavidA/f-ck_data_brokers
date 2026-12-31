// The decisions extracted out of the views, pinned as pure types:
// ProfilePages, ProfilePrefill, MailboxPages, LaunchGate, FormSeed,
// ScreenRunGate and the Walkthrough status words. Views render; these
// decide — and these tests are where a wrong decision is caught.

import XCTest
@testable import FDBApp

final class ExtractedDecisionsTests: XCTestCase {

    // MARK: ProfilePages

    func test_profile_pages_keep_identity_domains_and_locations_apart() {
        XCTAssertEqual(ProfilePages.all.map(\.title),
                       ["Name and email", "Your domains (optional)", "Mailing location",
                        "Legal jurisdiction location"])
        XCTAssertEqual(ProfilePages.all[0].ids, ["name", "email", "email2", "reply_only"],
                       "the domain fields no longer ride on page 1")
        XCTAssertEqual(ProfilePages.all[1].ids, ["alias_domain", "own_domain"])
        XCTAssertEqual(ProfilePages.all[2].ids, ["country", "region", "city"])
        XCTAssertEqual(ProfilePages.all[3].ids, ["country", "region", "city"])
        XCTAssertEqual(ProfilePages.page(at: -1).title, "Name and email")
        XCTAssertEqual(ProfilePages.page(at: 99).title, "Legal jurisdiction location")
        XCTAssertEqual(ProfilePages.pageLabel(at: 1), "page 2 of 4")
    }

    func test_profile_page_problem_validates_on_tap_only() {
        XCTAssertEqual(ProfilePages.problem(page: 0, text: ["name": "123"], emailEntries: ["a@b.c"]),
                       "The tool needs a name for the letters.")
        XCTAssertEqual(ProfilePages.problem(page: 0, text: ["name": "Avery"], emailEntries: []),
                       "Give at least one email address.")
        XCTAssertNil(ProfilePages.problem(page: 0, text: ["name": "Avery"], emailEntries: ["a@b.c"]))
        XCTAssertNil(ProfilePages.problem(page: 1, text: [:], emailEntries: []),
                     "the domains page is all optional")
        XCTAssertEqual(ProfilePages.problem(page: 2, text: [:], emailEntries: []),
                       "Pick a country or territory.")
        XCTAssertNil(ProfilePages.problem(page: 2, text: ["country": "United States"], emailEntries: []))
        XCTAssertNil(ProfilePages.problem(page: 3, text: [:], emailEntries: []))
    }

    func test_email_answers_join_the_list_top_first() {
        XCTAssertNil(ProfilePages.emailAnswers(from: []))
        XCTAssertEqual(ProfilePages.emailAnswers(from: ["a@b.c"])?.email, "a@b.c")
        XCTAssertEqual(ProfilePages.emailAnswers(from: ["a@b.c"])?.email2, "")
        let answers = ProfilePages.emailAnswers(from: ["a@b.c", "a2@b.c", "a3@b.c"])
        XCTAssertEqual(answers?.email, "a@b.c")
        XCTAssertEqual(answers?.email2, "a2@b.c, a3@b.c")
    }

    func test_place_derivation_preserves_an_unedited_saved_place() {
        XCTAssertEqual(ProfilePages.place(mailingCountry: "United States", mailingRegion: "Oregon",
                                          jurisdictionCountry: "", jurisdictionRegion: "",
                                          sameAsMailing: true, jurisdictionEdited: false,
                                          preservedPlace: ""),
                       "oregon")
        XCTAssertEqual(ProfilePages.place(mailingCountry: "United States", mailingRegion: "Oregon",
                                          jurisdictionCountry: "United States", jurisdictionRegion: "California",
                                          sameAsMailing: false, jurisdictionEdited: true,
                                          preservedPlace: "oregon"),
                       "california", "an edited jurisdiction derives its own place")
        XCTAssertEqual(ProfilePages.place(mailingCountry: "United States", mailingRegion: "Oregon",
                                          jurisdictionCountry: "United States", jurisdictionRegion: "California",
                                          sameAsMailing: false, jurisdictionEdited: false,
                                          preservedPlace: "oregon"),
                       "oregon", "an unedited jurisdiction keeps the saved place")
        XCTAssertEqual(ProfilePages.place(mailingCountry: "United States", mailingRegion: "Oregon",
                                          jurisdictionCountry: "United States", jurisdictionRegion: "California",
                                          sameAsMailing: false, jurisdictionEdited: false,
                                          preservedPlace: ""),
                       "california", "nothing saved to preserve: derive")
    }

    func test_prefill_restores_a_matching_jurisdiction_as_same_as_mailing() {
        var summary = Summary()
        summary.name = "Avery"; summary.country = "United States"; summary.region = "Oregon"
        summary.city = "Salem"; summary.place = "oregon"
        summary.aliasDomain = "optout.example.com"; summary.ownDomain = "example.com"
        summary.replyOnly = true; summary.emails = ["a@b.c", "a2@b.c"]
        let prefill = ProfilePrefill.make(from: summary)
        XCTAssertTrue(prefill.sameAsMailing)
        XCTAssertEqual(prefill.jurisdictionText, [:])
        XCTAssertTrue(prefill.aliasDomainEnabled)
        XCTAssertTrue(prefill.ownDomainEnabled)
        XCTAssertEqual(prefill.savedAliasDomain, "optout.example.com")
        XCTAssertEqual(prefill.emailEntries, ["a@b.c", "a2@b.c"])
        XCTAssertEqual(prefill.text["country"], "United States")
        XCTAssertEqual(prefill.toggles["reply_only"], true)
    }

    func test_prefill_preserves_a_place_from_a_different_jurisdiction() {
        var summary = Summary()
        summary.country = "United States"; summary.region = "Oregon"; summary.city = "Salem"
        summary.place = "california"
        let prefill = ProfilePrefill.make(from: summary)
        XCTAssertFalse(prefill.sameAsMailing)
        XCTAssertEqual(prefill.jurisdictionText,
                       ["country": "United States", "region": "Oregon", "city": "Salem"])
        XCTAssertFalse(prefill.jurisdictionEdited)
        XCTAssertEqual(prefill.preservedPlace, "california")
        XCTAssertFalse(prefill.aliasDomainEnabled, "no saved domain: the checkbox starts off")
    }

    // MARK: MailboxPages

    func test_mailbox_pages_follow_the_provider() {
        XCTAssertEqual(MailboxPages.pages(provider: "smtp").map(\.title),
                       ["Email address", "Sending (SMTP)", "Reading (IMAP)"])
        XCTAssertEqual(MailboxPages.pages(provider: "bridge").count, 3)
        XCTAssertEqual(MailboxPages.pages(provider: "graph").map(\.ids),
                       [["mailbox_address", "mailbox_other_email", "provider"],
                        ["oauth_id", "tenant", "remember"]])
        XCTAssertEqual(MailboxPages.pages(provider: "gmail").map(\.ids),
                       [["mailbox_address", "mailbox_other_email", "provider"],
                        ["oauth_id", "remember"]])
        XCTAssertEqual(MailboxPages.pages(provider: "clear").map(\.title), ["Mailbox"])
    }

    func test_mailbox_page_problem_requires_address_then_servers() {
        XCTAssertNil(MailboxPages.problem(page: 0, text: ["provider": "clear"]))
        XCTAssertEqual(MailboxPages.problem(page: 0, text: ["mailbox_address": MailServers.otherSentinel,
                                                        "mailbox_other_email": ""]),
                       "Give the email address for Other.")
        XCTAssertNil(MailboxPages.problem(page: 0, text: ["mailbox_address": MailServers.otherSentinel,
                                                      "mailbox_other_email": "a@b.c"]))
        XCTAssertNil(MailboxPages.problem(page: 0, text: ["mailbox_address": "a@b.c"]))
        XCTAssertEqual(MailboxPages.problem(page: 1, text: ["provider": "smtp"]), "Give the SMTP server.")
        XCTAssertEqual(MailboxPages.problem(page: 1, text: ["provider": "bridge"]), "Give the SMTP server.")
        XCTAssertNil(MailboxPages.problem(page: 1, text: ["provider": "gmail"]),
                     "sign-in pages have no server field")
        XCTAssertEqual(MailboxPages.problem(page: 2, text: ["provider": "smtp"]), "Give the IMAP server.")
    }

    func test_resolved_address_uses_the_typed_one_for_other() {
        XCTAssertEqual(MailboxPages.resolvedAddress(mailboxAddress: MailServers.otherSentinel,
                                                otherEmail: "  a@b.c  "), "a@b.c")
        XCTAssertEqual(MailboxPages.resolvedAddress(mailboxAddress: "a@b.c", otherEmail: "x@y.z"), "a@b.c")
    }

    func test_fill_follows_the_address_but_keeps_a_hand_edited_server() {
        let gmail = MailboxPages.fill(side: "smtp", provider: "smtp", email: "a@gmail.com",
                                      currentServer: "", currentSecurity: "", currentUser: "",
                                      lastSuggested: "", force: false)
        XCTAssertEqual(gmail?.server, "smtp.gmail.com:587")
        XCTAssertEqual(gmail?.security, "starttls")
        XCTAssertEqual(gmail?.user, "a@gmail.com")
        XCTAssertEqual(gmail?.lastSuggested, "smtp.gmail.com:587")

        let handEdited = MailboxPages.fill(side: "smtp", provider: "smtp", email: "a@gmail.com",
                                           currentServer: "mail.example.com:25", currentSecurity: "ssl",
                                           currentUser: "old", lastSuggested: "smtp.gmail.com:587",
                                           force: false)
        XCTAssertEqual(handEdited?.server, "mail.example.com:25", "a hand-edited server stays")
        XCTAssertEqual(handEdited?.security, "ssl")
        XCTAssertEqual(handEdited?.user, "a@gmail.com", "the user always follows the address")
        XCTAssertEqual(handEdited?.lastSuggested, "smtp.gmail.com:587")

        let stillSuggested = MailboxPages.fill(side: "smtp", provider: "smtp", email: "a@gmail.com",
                                               currentServer: "smtp.gmail.com:587", currentSecurity: "starttls",
                                               currentUser: "old", lastSuggested: "smtp.gmail.com:587",
                                               force: false)
        XCTAssertEqual(stillSuggested?.server, "smtp.gmail.com:587")

        let forced = MailboxPages.fill(side: "imap", provider: "bridge", email: "a@proton.me",
                                       currentServer: "mail.example.com:993", currentSecurity: "ssl",
                                       currentUser: "old", lastSuggested: "", force: true)
        XCTAssertEqual(forced?.server, "127.0.0.1:1143")

        XCTAssertNil(MailboxPages.fill(side: "smtp", provider: "graph", email: "a@outlook.com",
                                       currentServer: "", currentSecurity: "", currentUser: "",
                                       lastSuggested: "", force: true),
                     "sign-in providers have no side fill")
        XCTAssertNil(MailboxPages.fill(side: "smtp", provider: "smtp", email: "",
                                       currentServer: "", currentSecurity: "", currentUser: "",
                                       lastSuggested: "", force: true))
        XCTAssertNil(MailboxPages.fill(side: "smtp", provider: "smtp", email: "a@unknown.example",
                                       currentServer: "", currentSecurity: "", currentUser: "",
                                       lastSuggested: "", force: true),
                     "unknown domains suggest nothing")
    }

    // MARK: LaunchGate

    private func completeSummary() -> Summary {
        var summary = Summary()
        summary.hasProfile = true; summary.placeValid = true
        summary.drafts = 1; summary.sentCount = 1
        return summary
    }

    func test_launch_gate_shows_splash_once_before_the_walkthrough() {
        XCTAssertEqual(LaunchGate.destination(showWalkthrough: true, walkthroughDismissed: false,
                                              introSeen: false, load: .notSetYet,
                                              mail: MailFacts(), skipped: []), .splash)
        XCTAssertEqual(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: false,
                                              introSeen: true, load: .notSetYet,
                                              mail: MailFacts(), skipped: []), .walkthrough)
    }

    func test_launch_gate_walks_until_every_step_is_done_or_skipped() {
        let incomplete = Summary()
        XCTAssertEqual(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: false,
                                              introSeen: true, load: .loaded(incomplete),
                                              mail: MailFacts(), skipped: []), .walkthrough)
        XCTAssertEqual(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: false,
                                              introSeen: true, load: .loaded(completeSummary()),
                                              mail: MailFacts(exists: true), skipped: []), .main)
        XCTAssertEqual(LaunchGate.destination(showWalkthrough: true, walkthroughDismissed: false,
                                              introSeen: true, load: .loaded(completeSummary()),
                                              mail: MailFacts(exists: true), skipped: []), .walkthrough,
                       "explicit re-entry wins")
        XCTAssertEqual(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: true,
                                              introSeen: true, load: .loaded(incomplete),
                                              mail: MailFacts(), skipped: []), .main)
        XCTAssertEqual(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: false,
                                              introSeen: true, load: .unreadable("bad"),
                                              mail: MailFacts(), skipped: []), .main)
    }

    func test_list_download_guard_needs_a_profile_a_place_and_no_list() {
        var summary = Summary()
        summary.hasProfile = true; summary.placeValid = true
        XCTAssertTrue(LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: false, busy: false))
        XCTAssertFalse(LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: true, busy: false))
        XCTAssertFalse(LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: false, busy: true))
        summary.hasList = true
        XCTAssertFalse(LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: false, busy: false))
        summary.hasList = false; summary.placeValid = false
        XCTAssertFalse(LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: false, busy: false))
        XCTAssertFalse(LaunchGate.shouldDownloadList(load: .notSetYet, attempted: false, busy: false))
    }

    // MARK: FormSeed and ScreenRunGate

    func test_form_seed_defaults_and_values_fill_untouched_fields() {
        let fields = [
            Field(id: "name", label: "Name", kind: .text),
            Field(id: "limit", label: "Limit", kind: .number),
            Field(id: "flag", label: "Flag", kind: .toggle),
        ]
        var limitField = fields[1]; limitField.def = "20"
        var flagField = fields[2]; flagField.defOn = true
        let seeded = FormSeed.defaults(for: [fields[0], limitField, flagField])
        XCTAssertEqual(seeded.text, ["name": "", "limit": "20"])
        XCTAssertEqual(seeded.toggles, ["flag": true])

        let values = FormSeed.values(for: [fields[0], limitField, flagField],
                                     text: ["name": "Avery"], toggles: [:])
        XCTAssertEqual(values.text["name"], "Avery")
        XCTAssertEqual(values.text["limit"], "20", "untouched fields take their default")
        XCTAssertEqual(values.toggles["flag"], true)
    }

    func test_run_gate_asks_the_warning_once_and_blocks_mail_without_a_profile() {
        XCTAssertTrue(ScreenRunGate.asksWarning(screenID: "letters",
                                                facts: Facts(hasProfile: true, warningNeeded: true),
                                                warningToggle: false))
        XCTAssertFalse(ScreenRunGate.asksWarning(screenID: "letters",
                                                 facts: Facts(hasProfile: true, warningNeeded: true),
                                                 warningToggle: true))
        XCTAssertFalse(ScreenRunGate.asksWarning(screenID: "send",
                                                 facts: Facts(hasProfile: true, warningNeeded: true),
                                                 warningToggle: false))

        XCTAssertTrue(ScreenRunGate.blocksForMissingProfile(
            screen: YouScreens.mailbox, facts: Facts(), values: Values(text: ["provider": "smtp"])))
        XCTAssertFalse(ScreenRunGate.blocksForMissingProfile(
            screen: YouScreens.mailbox, facts: Facts(), values: Values(text: ["provider": "clear"])),
            "clear is allowed without a profile")
        XCTAssertFalse(ScreenRunGate.blocksForMissingProfile(
            screen: YouScreens.mailbox, facts: Facts(hasProfile: true),
            values: Values(text: ["provider": "smtp"])))
        XCTAssertFalse(ScreenRunGate.blocksForMissingProfile(
            screen: YouScreens.profile, facts: Facts(), values: Values()))
    }

    // MARK: Walkthrough status words

    func test_status_words_prefer_done_then_skipped_then_current() {
        var summary = Summary()
        summary.hasProfile = true; summary.placeValid = true
        XCTAssertEqual(Walkthrough.status(of: .details, summary: summary, mail: MailFacts(),
                                          skipped: [], isCurrent: false), "Done")
        XCTAssertEqual(Walkthrough.status(of: .details, summary: summary, mail: MailFacts(),
                                          skipped: ["details"], isCurrent: false), "Done",
                       "state truth wins over a skip stamp")
        XCTAssertEqual(Walkthrough.status(of: .mailbox, summary: summary, mail: MailFacts(),
                                          skipped: ["mailbox"], isCurrent: true), "Skipped")
        XCTAssertEqual(Walkthrough.status(of: .letters, summary: summary, mail: MailFacts(),
                                          skipped: [], isCurrent: true), "In Progress")
        XCTAssertEqual(Walkthrough.status(of: .letters, summary: summary, mail: MailFacts(),
                                          skipped: [], isCurrent: false), "Not done")
        XCTAssertEqual(Walkthrough.status(of: .letters, summary: nil, mail: MailFacts(),
                                          skipped: [], isCurrent: false), "Not done")
        XCTAssertEqual(Walkthrough.statusIcon("Done"), "checkmark.circle.fill")
        XCTAssertEqual(Walkthrough.statusIcon("Not done"), "circle")
    }

    func test_completed_count_counts_done_and_skipped_only() {
        var summary = Summary()
        summary.hasProfile = true; summary.placeValid = true
        XCTAssertEqual(Walkthrough.completedCount(summary: summary, mail: MailFacts(),
                                                  skipped: ["mailbox"], selected: .letters), 2)
        XCTAssertEqual(Walkthrough.completedCount(summary: nil, mail: MailFacts(),
                                                  skipped: [], selected: .details), 0)
        XCTAssertTrue(Walkthrough.setupStarted(summary: nil, mail: MailFacts(), skipped: ["send"]))
        XCTAssertFalse(Walkthrough.setupStarted(summary: nil, mail: MailFacts(), skipped: []))
    }
}
