// Walkthrough Done criteria (D5): raw facts only, per step. The plist is never a gate.
//
// Swift Testing: pure decision types only, no Config or I/O.

import Testing
@testable import FDBApp

@Suite("Walkthrough")
struct WalkthroughTests {

    private func done(_ step: WalkthroughStep, _ summary: Summary, _ mail: MailFacts = MailFacts()) -> Bool {
        step.isDone(summary: summary, mail: mail)
    }

    @Test("each step is done from raw facts only")
    func eachStepIsDoneFromRawFactsOnly() {
        var summary = Summary()
        #expect(!done(.details, summary))
        summary.hasProfile = true
        #expect(!done(.details, summary), "a profile without a valid place is not Done")
        summary.placeValid = true
        #expect(done(.details, summary))

        // The list is not a step: it downloads automatically after the
        // details, so no WalkthroughStep is gated on hasList.
        #expect(WalkthroughStep.allCases.count == 4)

        #expect(!done(.mailbox, summary))
        #expect(done(.mailbox, summary, MailFacts(exists: true)))
        #expect(WalkthroughStep.mailbox.optional)

        #expect(!done(.letters, summary))
        summary.drafts = 1
        #expect(done(.letters, summary))
        summary.drafts = 0
        summary.formsWaiting = 1
        #expect(done(.letters, summary), "a form sheet counts as having drafts")

        summary.drafts = 0
        summary.formsWaiting = 0
        summary.sentCount = 1
        #expect(done(.letters, summary), "letters already sent stay Done once the drafts are gone")

        #expect(done(.send, summary))
        summary.sentCount = 0
        #expect(!done(.send, summary))
    }

    struct DomainPipeCase: Sendable {
        let enabled: Bool
        let saved: String
        let expected: String?
    }

    @Test("domain pipe clears a saved value only when disabled", arguments: [
        DomainPipeCase(enabled: true, saved: "optout.example.com", expected: nil),
        DomainPipeCase(enabled: false, saved: "optout.example.com", expected: "-"),
        DomainPipeCase(enabled: false, saved: "", expected: ""),
    ])
    func domainPipeClearsASavedValueOnlyWhenDisabled(_ c: DomainPipeCase) {
        #expect(ProfilePages.domainPipe(enabled: c.enabled, saved: c.saved) == c.expected)
    }

    @Test("first unfinished ignores skip stamps")
    func firstUnfinishedIgnoresSkipStamps() {
        var summary = Summary()
        summary.hasProfile = true
        summary.placeValid = true
        // Mailbox was skipped, not finished: Continue resumes there,
        // not at the letters step after it.
        #expect(Walkthrough.firstUnfinished(summary: summary, mail: MailFacts()) == .mailbox)
        summary.drafts = 1
        summary.sentCount = 1
        #expect(Walkthrough.firstUnfinished(summary: summary, mail: MailFacts(exists: true)) == nil,
                "every step Done: nothing unfinished to resume at")
    }

    @Test("completion is done or skipped and state truth wins")
    func completionIsDoneOrSkippedAndStateTruthWins() {
        var summary = Summary()
        summary.hasProfile = true
        summary.placeValid = true
        summary.drafts = 1
        summary.sentCount = 1
        #expect(!Walkthrough.isComplete(summary: summary, mail: MailFacts(), skipped: []),
                "mailbox is neither Done nor Skipped")
        #expect(Walkthrough.isComplete(summary: summary, mail: MailFacts(), skipped: ["mailbox"]))
        // A Done step needs no skip stamp, and a skip stamp never hides a Done step.
        #expect(Walkthrough.isComplete(summary: summary, mail: MailFacts(exists: true), skipped: ["mailbox"]))
    }
}
