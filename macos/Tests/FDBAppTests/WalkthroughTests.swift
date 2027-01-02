// Walkthrough Done criteria (D5): raw facts only, per step. The plist is never a gate.
//
// Swift Testing: pure decision types only, no Config or I/O.

import Testing
@testable import FDBApp

@Suite("Walkthrough")
struct WalkthroughTests {

    private func done(_ step: WalkthroughStep, _ summary: Summary, _ mail: MailFacts = MailFacts(),
                      reviewed: Bool = false) -> Bool {
        step.isDone(summary: summary, mail: mail, reviewed: reviewed)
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
        #expect(WalkthroughStep.allCases.count == 5)
        // Review sits between letters and send, and drafts alone do
        // not finish it: only a review stamp or a sent first set does.
        #expect(WalkthroughStep.allCases[3] == .review)
        summary.drafts = 1
        #expect(!done(.review, summary), "drafts written, not yet read")
        #expect(done(.review, summary, MailFacts(), reviewed: true))
        summary.sentCount = 1
        #expect(done(.review, summary), "already sent: nothing left to review")
        summary.drafts = 0
        summary.sentCount = 0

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
        // Drafts written but not yet reviewed: Continue resumes at the
        // review step, not straight at Send.
        summary.drafts = 1
        #expect(Walkthrough.firstUnfinished(summary: summary, mail: MailFacts(exists: true)) == .review)
        #expect(Walkthrough.firstUnfinished(summary: summary, mail: MailFacts(exists: true),
                                            reviewed: true) == .send)
        summary.sentCount = 1
        #expect(Walkthrough.firstUnfinished(summary: summary, mail: MailFacts(exists: true)) == nil,
                "every step Done: nothing unfinished to resume at")
    }

    @Test("successor steps are blocked until predecessors are done or skipped")
    func successorStepsBlockedUntilPredecessorsFinished() {
        var summary = Summary()
        #expect(Walkthrough.canSelect(.details, summary: summary, mail: MailFacts(), skipped: []))
        #expect(!Walkthrough.canSelect(.mailbox, summary: summary, mail: MailFacts(), skipped: []),
                "no profile yet: the mailbox step stays shut")
        summary.hasProfile = true
        summary.placeValid = true
        #expect(Walkthrough.canSelect(.mailbox, summary: summary, mail: MailFacts(), skipped: []))
        #expect(!Walkthrough.canSelect(.letters, summary: summary, mail: MailFacts(), skipped: []))
        #expect(Walkthrough.canSelect(.letters, summary: summary, mail: MailFacts(), skipped: ["mailbox"]),
                "a skipped predecessor counts as passed")
        summary.drafts = 1
        #expect(!Walkthrough.canSelect(.send, summary: summary, mail: MailFacts(exists: true), skipped: []),
                "drafts written but not reviewed: Send stays shut")
        #expect(Walkthrough.canSelect(.send, summary: summary, mail: MailFacts(exists: true), skipped: [],
                                      reviewed: true))
        #expect(Walkthrough.canSelect(.send, summary: summary, mail: MailFacts(exists: true), skipped: ["review"]))
        #expect(!Walkthrough.canSelect(.letters, summary: nil, mail: MailFacts(), skipped: []),
                "no records at all: only the first step opens")
    }

    @Test("completion is done or skipped and state truth wins")
    func completionIsDoneOrSkippedAndStateTruthWins() {
        var summary = Summary()
        summary.hasProfile = true
        summary.placeValid = true
        summary.drafts = 1
        // Review not yet stamped and nothing sent: not complete even
        // with every other step Done or Skipped.
        #expect(!Walkthrough.isComplete(summary: summary, mail: MailFacts(exists: true), skipped: []),
                "the review step is unfinished")
        #expect(Walkthrough.isComplete(summary: summary, mail: MailFacts(exists: true), skipped: ["send"],
                                       reviewed: true),
                "reviewed and send skipped: complete")
        summary.sentCount = 1
        #expect(!Walkthrough.isComplete(summary: summary, mail: MailFacts(), skipped: []),
                "mailbox is neither Done nor Skipped")
        #expect(Walkthrough.isComplete(summary: summary, mail: MailFacts(), skipped: ["mailbox"]))
        // A Done step needs no skip stamp, and a skip stamp never hides a Done step.
        #expect(Walkthrough.isComplete(summary: summary, mail: MailFacts(exists: true), skipped: ["mailbox"]))
    }
}
