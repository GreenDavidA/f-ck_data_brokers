// The decisions extracted out of the views, pinned as pure types:
// ProfilePages, ProfilePrefill, MailboxPages, LaunchGate, FormSeed,
// ScreenRunGate and the Walkthrough status words. Views render; these
// decide — and these tests are where a wrong decision is caught.
//
// Swift Testing pilot: pure decision types only. Tests that touch
// Config/UserDefaults stay on XCTest until the Config seam is used
// everywhere; never mix XCTAssert* into a @Test (a failing assertion
// inside @Test silently passes).

import Testing
@testable import FDBApp

@Suite("Extracted decisions")
struct ExtractedDecisionsTests {

    // MARK: ProfilePages

    @Test("profile pages keep identity, domains and locations apart")
    func profilePagesKeepIdentityDomainsAndLocationsApart() {
        #expect(ProfilePages.all.map(\.title) == ["Name and email", "Your domains (optional)", "Mailing location",
                         "Legal jurisdiction location"])
        #expect(ProfilePages.all[0].ids == ["name", "email", "email2", "reply_only"],
                "the domain fields no longer ride on page 1")
        #expect(ProfilePages.all[1].ids == ["alias_domain", "own_domain"])
        #expect(ProfilePages.all[2].ids == ["country", "region", "city"])
        #expect(ProfilePages.all[3].ids == ["country", "region", "city"])
        #expect(ProfilePages.page(at: -1).title == "Name and email")
        #expect(ProfilePages.page(at: 99).title == "Legal jurisdiction location")
        #expect(ProfilePages.pageLabel(at: 1) == "page 2 of 4")
    }

    struct ProfileProblemCase: Sendable {
        let page: Int
        let text: [String: String]
        let emailEntries: [String]
        let expected: String?
    }

    @Test("profile page problem validates on tap only", arguments: [
        ProfileProblemCase(page: 0, text: ["name": "123"], emailEntries: ["a@b.c"],
                           expected: "The tool needs a name for the letters."),
        ProfileProblemCase(page: 0, text: ["name": "Avery"], emailEntries: [],
                           expected: "Give at least one email address."),
        ProfileProblemCase(page: 0, text: ["name": "Avery"], emailEntries: ["a@b.c"], expected: nil),
        ProfileProblemCase(page: 1, text: [:], emailEntries: [], expected: nil),
        ProfileProblemCase(page: 2, text: [:], emailEntries: [],
                           expected: "Pick a country or territory."),
        ProfileProblemCase(page: 2, text: ["country": "United States"], emailEntries: [], expected: nil),
        ProfileProblemCase(page: 3, text: [:], emailEntries: [], expected: nil),
    ])
    func profilePageProblemValidatesOnTapOnly(_ c: ProfileProblemCase) {
        #expect(ProfilePages.problem(page: c.page, text: c.text, emailEntries: c.emailEntries) == c.expected)
    }

    @Test("email answers join the list top first")
    func emailAnswersJoinTheListTopFirst() {
        #expect(ProfilePages.emailAnswers(from: []) == nil)
        #expect(ProfilePages.emailAnswers(from: ["a@b.c"])?.email == "a@b.c")
        #expect(ProfilePages.emailAnswers(from: ["a@b.c"])?.email2 == "")
        let answers = ProfilePages.emailAnswers(from: ["a@b.c", "a2@b.c", "a3@b.c"])
        #expect(answers?.email == "a@b.c")
        #expect(answers?.email2 == "a2@b.c, a3@b.c")
    }

    struct PlaceCase: Sendable {
        let mailingCountry: String
        let mailingRegion: String
        let jurisdictionCountry: String
        let jurisdictionRegion: String
        let sameAsMailing: Bool
        let jurisdictionEdited: Bool
        let preservedPlace: String
        let expected: String
    }

    @Test("place derivation preserves an unedited saved place", arguments: [
        PlaceCase(mailingCountry: "United States", mailingRegion: "Oregon",
                  jurisdictionCountry: "", jurisdictionRegion: "",
                  sameAsMailing: true, jurisdictionEdited: false, preservedPlace: "",
                  expected: "oregon"),
        PlaceCase(mailingCountry: "United States", mailingRegion: "Oregon",
                  jurisdictionCountry: "United States", jurisdictionRegion: "California",
                  sameAsMailing: false, jurisdictionEdited: true, preservedPlace: "oregon",
                  expected: "california"),
        PlaceCase(mailingCountry: "United States", mailingRegion: "Oregon",
                  jurisdictionCountry: "United States", jurisdictionRegion: "California",
                  sameAsMailing: false, jurisdictionEdited: false, preservedPlace: "oregon",
                  expected: "oregon"),
        PlaceCase(mailingCountry: "United States", mailingRegion: "Oregon",
                  jurisdictionCountry: "United States", jurisdictionRegion: "California",
                  sameAsMailing: false, jurisdictionEdited: false, preservedPlace: "",
                  expected: "california"),
    ])
    func placeDerivationPreservesAnUneditedSavedPlace(_ c: PlaceCase) {
        #expect(ProfilePages.place(mailingCountry: c.mailingCountry, mailingRegion: c.mailingRegion,
                                   jurisdictionCountry: c.jurisdictionCountry,
                                   jurisdictionRegion: c.jurisdictionRegion,
                                   sameAsMailing: c.sameAsMailing,
                                   jurisdictionEdited: c.jurisdictionEdited,
                                   preservedPlace: c.preservedPlace) == c.expected)
    }

    @Test("prefill restores a matching jurisdiction as same as mailing")
    func prefillRestoresAMatchingJurisdictionAsSameAsMailing() {
        var summary = Summary()
        summary.name = "Avery"; summary.country = "United States"; summary.region = "Oregon"
        summary.city = "Salem"; summary.place = "oregon"
        summary.aliasDomain = "optout.example.com"; summary.ownDomain = "example.com"
        summary.replyOnly = true; summary.emails = ["a@b.c", "a2@b.c"]
        let prefill = ProfilePrefill.make(from: summary)
        #expect(prefill.sameAsMailing)
        #expect(prefill.jurisdictionText == [:])
        #expect(prefill.aliasDomainEnabled)
        #expect(prefill.ownDomainEnabled)
        #expect(prefill.savedAliasDomain == "optout.example.com")
        #expect(prefill.emailEntries == ["a@b.c", "a2@b.c"])
        #expect(prefill.text["country"] == "United States")
        #expect(prefill.toggles["reply_only"] == true)
    }

    @Test("prefill preserves a place from a different jurisdiction")
    func prefillPreservesAPlaceFromADifferentJurisdiction() {
        var summary = Summary()
        summary.country = "United States"; summary.region = "Oregon"; summary.city = "Salem"
        summary.place = "california"
        let prefill = ProfilePrefill.make(from: summary)
        #expect(!prefill.sameAsMailing)
        #expect(prefill.jurisdictionText == ["country": "United States", "region": "Oregon", "city": "Salem"])
        #expect(!prefill.jurisdictionEdited)
        #expect(prefill.preservedPlace == "california")
        #expect(!prefill.aliasDomainEnabled, "no saved domain: the checkbox starts off")
    }

    // MARK: MailboxPages

    struct MailboxPagesCase: Sendable {
        let provider: String
        let titles: [String]
        let ids: [[String]]?
    }

    @Test("mailbox pages follow the provider", arguments: [
        MailboxPagesCase(provider: "smtp",
                         titles: ["Email address", "Sending (SMTP)", "Reading (IMAP)"], ids: nil),
        MailboxPagesCase(provider: "bridge",
                         titles: ["Email address", "Sending (SMTP)", "Reading (IMAP)"], ids: nil),
        MailboxPagesCase(provider: "graph", titles: [], ids: [
            ["mailbox_address", "mailbox_other_email", "provider"],
            ["oauth_id", "tenant", "remember"]]),
        MailboxPagesCase(provider: "gmail", titles: [], ids: [
            ["mailbox_address", "mailbox_other_email", "provider"],
            ["oauth_id", "remember"]]),
        MailboxPagesCase(provider: "clear", titles: ["Mailbox"], ids: nil),
    ])
    func mailboxPagesFollowTheProvider(_ c: MailboxPagesCase) {
        let pages = MailboxPages.pages(provider: c.provider)
        if !c.titles.isEmpty {
            #expect(pages.map(\.title) == c.titles)
        }
        if let ids = c.ids {
            #expect(pages.map(\.ids) == ids)
        }
    }

    struct MailboxProblemCase: Sendable {
        let page: Int
        let text: [String: String]
        let expected: String?
    }

    @Test("mailbox page problem requires address then servers", arguments: [
        MailboxProblemCase(page: 0, text: ["provider": "clear"], expected: nil),
        MailboxProblemCase(page: 0, text: ["mailbox_address": MailServers.otherSentinel,
                                           "mailbox_other_email": ""],
                           expected: "Give the email address for Other."),
        MailboxProblemCase(page: 0, text: ["mailbox_address": MailServers.otherSentinel,
                                           "mailbox_other_email": "a@b.c"], expected: nil),
        MailboxProblemCase(page: 0, text: ["mailbox_address": "a@b.c"], expected: nil),
        MailboxProblemCase(page: 1, text: ["provider": "smtp"], expected: "Give the SMTP server."),
        MailboxProblemCase(page: 1, text: ["provider": "bridge"], expected: "Give the SMTP server."),
        MailboxProblemCase(page: 1, text: ["provider": "gmail"], expected: nil),
        MailboxProblemCase(page: 2, text: ["provider": "smtp"], expected: "Give the IMAP server."),
    ])
    func mailboxPageProblemRequiresAddressThenServers(_ c: MailboxProblemCase) {
        #expect(MailboxPages.problem(page: c.page, text: c.text) == c.expected)
    }

    struct ResolvedAddressCase: Sendable {
        let mailboxAddress: String
        let otherEmail: String
        let expected: String
    }

    @Test("resolved address uses the typed one for Other", arguments: [
        ResolvedAddressCase(mailboxAddress: MailServers.otherSentinel, otherEmail: "  a@b.c  ",
                            expected: "a@b.c"),
        ResolvedAddressCase(mailboxAddress: "a@b.c", otherEmail: "x@y.z", expected: "a@b.c"),
    ])
    func resolvedAddressUsesTheTypedOneForOther(_ c: ResolvedAddressCase) {
        #expect(MailboxPages.resolvedAddress(mailboxAddress: c.mailboxAddress, otherEmail: c.otherEmail) == c.expected)
    }

    @Test("fill follows the address but keeps a hand-edited server")
    func fillFollowsTheAddressButKeepsAHandEditedServer() {
        let gmail = MailboxPages.fill(side: "smtp", provider: "smtp", email: "a@gmail.com",
                                      currentServer: "", currentSecurity: "", currentUser: "",
                                      lastSuggested: "", force: false)
        #expect(gmail?.server == "smtp.gmail.com:587")
        #expect(gmail?.security == "starttls")
        #expect(gmail?.user == "a@gmail.com")
        #expect(gmail?.lastSuggested == "smtp.gmail.com:587")

        let handEdited = MailboxPages.fill(side: "smtp", provider: "smtp", email: "a@gmail.com",
                                           currentServer: "mail.example.com:25", currentSecurity: "ssl",
                                           currentUser: "old", lastSuggested: "smtp.gmail.com:587",
                                           force: false)
        #expect(handEdited?.server == "mail.example.com:25", "a hand-edited server stays")
        #expect(handEdited?.security == "ssl")
        #expect(handEdited?.user == "a@gmail.com", "the user always follows the address")
        #expect(handEdited?.lastSuggested == "smtp.gmail.com:587")

        let stillSuggested = MailboxPages.fill(side: "smtp", provider: "smtp", email: "a@gmail.com",
                                               currentServer: "smtp.gmail.com:587", currentSecurity: "starttls",
                                               currentUser: "old", lastSuggested: "smtp.gmail.com:587",
                                               force: false)
        #expect(stillSuggested?.server == "smtp.gmail.com:587")

        let forced = MailboxPages.fill(side: "imap", provider: "bridge", email: "a@proton.me",
                                       currentServer: "mail.example.com:993", currentSecurity: "ssl",
                                       currentUser: "old", lastSuggested: "", force: true)
        #expect(forced?.server == "127.0.0.1:1143")

        #expect(MailboxPages.fill(side: "smtp", provider: "graph", email: "a@outlook.com",
                                  currentServer: "", currentSecurity: "", currentUser: "",
                                  lastSuggested: "", force: true) == nil,
                "sign-in providers have no side fill")
        #expect(MailboxPages.fill(side: "smtp", provider: "smtp", email: "",
                                  currentServer: "", currentSecurity: "", currentUser: "",
                                  lastSuggested: "", force: true) == nil)
        #expect(MailboxPages.fill(side: "smtp", provider: "smtp", email: "a@unknown.example",
                                  currentServer: "", currentSecurity: "", currentUser: "",
                                  lastSuggested: "", force: true) == nil,
                "unknown domains suggest nothing")
    }

    // MARK: LaunchGate

    private func completeSummary() -> Summary {
        var summary = Summary()
        summary.hasProfile = true; summary.placeValid = true
        summary.drafts = 1; summary.sentCount = 1
        return summary
    }

    @Test("launch gate shows splash once before the walkthrough")
    func launchGateShowsSplashOnceBeforeTheWalkthrough() {
        #expect(LaunchGate.destination(showWalkthrough: true, walkthroughDismissed: false,
                                       introSeen: false, load: .notSetYet,
                                       mail: MailFacts(), skipped: []) == .splash)
        #expect(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: false,
                                       introSeen: true, load: .notSetYet,
                                       mail: MailFacts(), skipped: []) == .walkthrough)
    }

    @Test("launch gate walks until every step is done or skipped")
    func launchGateWalksUntilEveryStepIsDoneOrSkipped() {
        let incomplete = Summary()
        #expect(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: false,
                                       introSeen: true, load: .loaded(incomplete),
                                       mail: MailFacts(), skipped: []) == .walkthrough)
        #expect(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: false,
                                       introSeen: true, load: .loaded(completeSummary()),
                                       mail: MailFacts(exists: true), skipped: []) == .main)
        #expect(LaunchGate.destination(showWalkthrough: true, walkthroughDismissed: false,
                                       introSeen: true, load: .loaded(completeSummary()),
                                       mail: MailFacts(exists: true), skipped: []) == .walkthrough,
                "explicit re-entry wins")
        #expect(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: true,
                                       introSeen: true, load: .loaded(incomplete),
                                       mail: MailFacts(), skipped: []) == .main)
        #expect(LaunchGate.destination(showWalkthrough: false, walkthroughDismissed: false,
                                       introSeen: true, load: .unreadable("bad"),
                                       mail: MailFacts(), skipped: []) == .main)
    }

    @Test("list download guard needs a profile, a place and no list")
    func listDownloadGuardNeedsAProfileAPlaceAndNoList() {
        var summary = Summary()
        summary.hasProfile = true; summary.placeValid = true
        #expect(LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: false, busy: false))
        #expect(!LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: true, busy: false))
        #expect(!LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: false, busy: true))
        summary.hasList = true
        #expect(!LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: false, busy: false))
        summary.hasList = false; summary.placeValid = false
        #expect(!LaunchGate.shouldDownloadList(load: .loaded(summary), attempted: false, busy: false))
        #expect(!LaunchGate.shouldDownloadList(load: .notSetYet, attempted: false, busy: false))
    }

    // MARK: FormSeed and ScreenRunGate

    @Test("form seed defaults and values fill untouched fields")
    func formSeedDefaultsAndValuesFillUntouchedFields() {
        let fields = [
            Field(id: "name", label: "Name", kind: .text),
            Field(id: "limit", label: "Limit", kind: .number),
            Field(id: "flag", label: "Flag", kind: .toggle),
        ]
        var limitField = fields[1]; limitField.def = "20"
        var flagField = fields[2]; flagField.defOn = true
        let seeded = FormSeed.defaults(for: [fields[0], limitField, flagField])
        #expect(seeded.text == ["name": "", "limit": "20"])
        #expect(seeded.toggles == ["flag": true])

        let values = FormSeed.values(for: [fields[0], limitField, flagField],
                                     text: ["name": "Avery"], toggles: [:])
        #expect(values.text["name"] == "Avery")
        #expect(values.text["limit"] == "20", "untouched fields take their default")
        #expect(values.toggles["flag"] == true)
    }

    @Test("run gate asks the warning once and blocks mail without a profile")
    func runGateAsksTheWarningOnceAndBlocksMailWithoutAProfile() {
        #expect(ScreenRunGate.asksWarning(screenID: "letters",
                                          facts: Facts(hasProfile: true, warningNeeded: true),
                                          warningToggle: false))
        #expect(!ScreenRunGate.asksWarning(screenID: "letters",
                                           facts: Facts(hasProfile: true, warningNeeded: true),
                                           warningToggle: true))
        #expect(!ScreenRunGate.asksWarning(screenID: "send",
                                           facts: Facts(hasProfile: true, warningNeeded: true),
                                           warningToggle: false))

        #expect(ScreenRunGate.blocksForMissingProfile(
            screen: YouScreens.mailbox, facts: Facts(), values: Values(text: ["provider": "smtp"])))
        #expect(!ScreenRunGate.blocksForMissingProfile(
            screen: YouScreens.mailbox, facts: Facts(), values: Values(text: ["provider": "clear"])),
                "clear is allowed without a profile")
        #expect(!ScreenRunGate.blocksForMissingProfile(
            screen: YouScreens.mailbox, facts: Facts(hasProfile: true),
            values: Values(text: ["provider": "smtp"])))
        #expect(!ScreenRunGate.blocksForMissingProfile(
            screen: YouScreens.profile, facts: Facts(), values: Values()))
    }

    // MARK: Walkthrough status words

    @Test("status words prefer done, then skipped, then current")
    func statusWordsPreferDoneThenSkippedThenCurrent() {
        var summary = Summary()
        summary.hasProfile = true; summary.placeValid = true
        #expect(Walkthrough.status(of: .details, summary: summary, mail: MailFacts(),
                                   skipped: [], isCurrent: false) == "Done")
        #expect(Walkthrough.status(of: .details, summary: summary, mail: MailFacts(),
                                   skipped: ["details"], isCurrent: false) == "Done",
                "state truth wins over a skip stamp")
        #expect(Walkthrough.status(of: .mailbox, summary: summary, mail: MailFacts(),
                                   skipped: ["mailbox"], isCurrent: true) == "Skipped")
        #expect(Walkthrough.status(of: .letters, summary: summary, mail: MailFacts(),
                                   skipped: [], isCurrent: true) == "In Progress")
        #expect(Walkthrough.status(of: .letters, summary: summary, mail: MailFacts(),
                                   skipped: [], isCurrent: false) == "Not done")
        #expect(Walkthrough.status(of: .letters, summary: nil, mail: MailFacts(),
                                   skipped: [], isCurrent: false) == "Not done")
        #expect(Walkthrough.statusIcon("Done") == "checkmark.circle.fill")
        #expect(Walkthrough.statusIcon("Not done") == "circle")
    }

    @Test("completed count counts done and skipped only")
    func completedCountCountsDoneAndSkippedOnly() {
        var summary = Summary()
        summary.hasProfile = true; summary.placeValid = true
        #expect(Walkthrough.completedCount(summary: summary, mail: MailFacts(),
                                           skipped: ["mailbox"], selected: .letters) == 2)
        #expect(Walkthrough.completedCount(summary: nil, mail: MailFacts(),
                                           skipped: [], selected: .details) == 0)
        #expect(Walkthrough.setupStarted(summary: nil, mail: MailFacts(), skipped: ["send"]))
        #expect(!Walkthrough.setupStarted(summary: nil, mail: MailFacts(), skipped: []))
    }
}
