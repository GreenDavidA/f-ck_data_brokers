// The dashboard action layer over raw facts: widget conditions and destinations, the narrow all-quiet
// rule (D6), and the bare quick actions (D10).

import XCTest
@testable import FDBApp

final class DashboardTests: XCTestCase {

    private func summary(_ mutate: (inout Summary) -> Void) -> Summary {
        var summary = Summary()
        summary.hasProfile = true
        summary.place = "oregon"
        summary.placeValid = true
        summary.hasList = true
        summary.brokers = 10
        mutate(&summary)
        return summary
    }

    private func ids(_ widgets: [DashboardWidget]) -> [String] { widgets.map(\.id) }

    func test_warning_gate_needs_warning_and_first_letter_drafts() {
        let gated = DashboardModel.widgets(summary: summary { $0.warningNeeded = true; $0.drafts = 2 },
                                           mail: MailFacts(), scheduleInstalled: true, schedule: ScheduleFacts())
        XCTAssertTrue(ids(gated).contains("warning"))
        XCTAssertEqual(gated.first { $0.id == "warning" }?.destination, "send")
        XCTAssertTrue(gated.first { $0.id == "warning" }?.detail.contains(DashboardModel.warningWords) == true)

        let noDrafts = DashboardModel.widgets(summary: summary { $0.warningNeeded = true },
                                              mail: MailFacts(), scheduleInstalled: true, schedule: ScheduleFacts())
        XCTAssertFalse(ids(noDrafts).contains("warning"))
    }

    func test_widget_conditions_and_destinations() {
        let widgets = DashboardModel.widgets(
            summary: summary {
                $0.heldCount = 1; $0.unreadNotices = 2; $0.overdue = 3; $0.refusedCount = 1
                $0.idWallCount = 1; $0.drafts = 1; $0.answerMailCount = 1; $0.formsWaiting = 2; $0.bouncedCount = 1
            },
            mail: MailFacts(exists: true, remember: false, transport: "smtp"),
            scheduleInstalled: false, schedule: nil)
        XCTAssertEqual(ids(widgets), ["held", "set-aside", "chase", "send-queue", "forms", "bounced", "nothing-scheduled"])
        XCTAssertEqual(widgets.first { $0.id == "chase" }?.destination, "chase")
        XCTAssertEqual(widgets.first { $0.id == "bounced" }?.destination, "list")

        let scheduled = DashboardModel.widgets(
            summary: summary { $0.hasList = false },
            mail: MailFacts(exists: true, remember: false, transport: "smtp"),
            scheduleInstalled: true, schedule: ScheduleFacts(dailyAt: "09:00", send: true, inbox: false, limit: 20))
        XCTAssertEqual(ids(scheduled), ["cant-send", "replies-not-checked", "no-list"])
    }

    func test_all_quiet_only_when_stack_is_empty_and_a_plist_exists() {
        let quiet = Summary()
        XCTAssertTrue(DashboardModel.isAllQuiet(widgets: [], scheduleInstalled: true))
        XCTAssertFalse(DashboardModel.isAllQuiet(widgets: [], scheduleInstalled: false),
                       "no plist: the nothing-scheduled widget would show, so never all-quiet")
        XCTAssertFalse(DashboardModel.isAllQuiet(widgets: [DashboardWidget(id: "x", title: "t", detail: "d",
                                                                      destination: "send", systemImage: "x")],
                                             scheduleInstalled: true))
        XCTAssertEqual(DashboardModel.allQuietText(summary: summary { $0.waiting = 4 },
                                               schedule: ScheduleFacts(dailyAt: "09:00", send: true, inbox: true, limit: 20)),
                   "All quiet — 4 requests sent and waiting. The Mac checks your mailbox daily at 09:00.")
    }

    func test_quick_actions_are_bare_and_inbox_needs_mail_json() {
        XCTAssertEqual(DashboardModel.quickActions(mail: MailFacts()).map(\.argv), [["auto", "--json"]])
        XCTAssertEqual(DashboardModel.quickActions(mail: MailFacts(exists: true)).map(\.argv),
                   [["auto", "--json"], ["inbox", "--json"]], "D10: bare argv, inbox only once mail.json exists")
    }

    func test_topline_chips_omit_zero_and_sort_descending() {
        let chips = DashboardModel.toplineChips(summary: summary {
            $0.byPhrase = ["sent, waiting": 2, "letter written, not sent": 5, "they say deleted": 1]
        })
        XCTAssertEqual(chips.map(\.phrase), ["letter written, not sent", "sent, waiting", "they say deleted"])
    }
}
