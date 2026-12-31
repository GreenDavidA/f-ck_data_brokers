// Walkthrough Done criteria (D5): raw facts only, per step. The plist is never a gate.

import XCTest
@testable import FDBApp

final class WalkthroughTests: XCTestCase {

    private func done(_ step: WalkthroughStep, _ summary: Summary, _ mail: MailFacts = MailFacts()) -> Bool {
        step.isDone(summary: summary, mail: mail)
    }

    func test_each_step_is_done_from_raw_facts_only() {
        var summary = Summary()
        XCTAssertFalse(done(.details, summary))
        summary.hasProfile = true
        XCTAssertFalse(done(.details, summary), "a profile without a valid place is not Done")
        summary.placeValid = true
        XCTAssertTrue(done(.details, summary))

        // The list is not a step: it downloads automatically after the
        // details, so no WalkthroughStep is gated on hasList.
        XCTAssertEqual(WalkthroughStep.allCases.count, 4)

        XCTAssertFalse(done(.mailbox, summary))
        XCTAssertTrue(done(.mailbox, summary, MailFacts(exists: true)))
        XCTAssertTrue(WalkthroughStep.mailbox.optional)

        XCTAssertFalse(done(.letters, summary))
        summary.drafts = 1
        XCTAssertTrue(done(.letters, summary))
        summary.drafts = 0
        summary.formsWaiting = 1
        XCTAssertTrue(done(.letters, summary), "a form sheet counts as having drafts")

        summary.drafts = 0
        summary.formsWaiting = 0
        summary.sentCount = 1
        XCTAssertTrue(done(.letters, summary), "letters already sent stay Done once the drafts are gone")

        XCTAssertTrue(done(.send, summary))
        summary.sentCount = 0
        XCTAssertFalse(done(.send, summary))
    }

    func test_domain_pipe_clears_a_saved_value_only_when_disabled() {
        XCTAssertNil(WalkthroughView.domainPipe(enabled: true, saved: "optout.example.com"),
                     "enabled pipes what the box holds")
        XCTAssertEqual(WalkthroughView.domainPipe(enabled: false, saved: "optout.example.com"), "-",
                       "disabling clears a saved domain, as a dash would")
        XCTAssertEqual(WalkthroughView.domainPipe(enabled: false, saved: ""), "",
                       "disabled with nothing saved pipes blank, a no-op")
    }

    func test_first_unfinished_ignores_skip_stamps() {
        var summary = Summary()
        summary.hasProfile = true
        summary.placeValid = true
        // Mailbox was skipped, not finished: Continue resumes there,
        // not at the letters step after it.
        XCTAssertEqual(Walkthrough.firstUnfinished(summary: summary, mail: MailFacts()), .mailbox)
        summary.drafts = 1
        summary.sentCount = 1
        XCTAssertNil(Walkthrough.firstUnfinished(summary: summary, mail: MailFacts(exists: true)),
                     "every step Done: nothing unfinished to resume at")
    }

    func test_completion_is_done_or_skipped_and_state_truth_wins() {
        var summary = Summary()
        summary.hasProfile = true
        summary.placeValid = true
        summary.drafts = 1
        summary.sentCount = 1
        XCTAssertFalse(Walkthrough.isComplete(summary: summary, mail: MailFacts(), skipped: []),
                       "mailbox is neither Done nor Skipped")
        XCTAssertTrue(Walkthrough.isComplete(summary: summary, mail: MailFacts(), skipped: ["mailbox"]))
        // A Done step needs no skip stamp, and a skip stamp never hides a Done step.
        XCTAssertTrue(Walkthrough.isComplete(summary: summary, mail: MailFacts(exists: true), skipped: ["mailbox"]))
    }
}
