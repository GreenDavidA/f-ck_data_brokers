// The dashboard action layer over raw facts: widget conditions and destinations, the narrow all-quiet
// rule (D6), and the bare quick actions (D10).
//
// Swift Testing: pure decision type only, no Config or I/O.

import Testing
@testable import FDBApp

@Suite("Dashboard")
struct DashboardTests {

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

    @Test("warning gate needs warning and first letter drafts")
    func warningGateNeedsWarningAndFirstLetterDrafts() {
        let gated = DashboardModel.widgets(summary: summary { $0.warningNeeded = true; $0.drafts = 2 },
                                           mail: MailFacts(), scheduleInstalled: true, schedule: ScheduleFacts())
        #expect(ids(gated).contains("warning"))
        #expect(gated.first { $0.id == "warning" }?.destination == "send")
        #expect(gated.first { $0.id == "warning" }?.detail.contains(DashboardModel.warningWords) == true)

        let noDrafts = DashboardModel.widgets(summary: summary { $0.warningNeeded = true },
                                              mail: MailFacts(), scheduleInstalled: true, schedule: ScheduleFacts())
        #expect(!ids(noDrafts).contains("warning"))
    }

    @Test("widget conditions and destinations")
    func widgetConditionsAndDestinations() {
        let widgets = DashboardModel.widgets(
            summary: summary {
                $0.heldCount = 1; $0.unreadNotices = 2; $0.overdue = 3; $0.refusedCount = 1
                $0.idWallCount = 1; $0.drafts = 1; $0.answerMailCount = 1; $0.formsWaiting = 2; $0.bouncedCount = 1
            },
            mail: MailFacts(exists: true, remember: false, transport: "smtp"),
            scheduleInstalled: false, schedule: nil)
        #expect(ids(widgets) == ["held", "set-aside", "chase", "send-queue", "forms", "bounced", "nothing-scheduled"])
        #expect(widgets.first { $0.id == "chase" }?.destination == "chase")
        #expect(widgets.first { $0.id == "bounced" }?.destination == "list")

        let scheduled = DashboardModel.widgets(
            summary: summary { $0.hasList = false },
            mail: MailFacts(exists: true, remember: false, transport: "smtp"),
            scheduleInstalled: true, schedule: ScheduleFacts(dailyAt: "09:00", send: true, inbox: false, limit: 20))
        #expect(ids(scheduled) == ["cant-send", "replies-not-checked", "no-list"])
    }

    @Test("all quiet only when stack is empty and a plist exists")
    func allQuietOnlyWhenStackIsEmptyAndAPlistExists() {
        let quiet = Summary()
        #expect(DashboardModel.isAllQuiet(widgets: [], scheduleInstalled: true))
        #expect(!DashboardModel.isAllQuiet(widgets: [], scheduleInstalled: false),
                "no plist: the nothing-scheduled widget would show, so never all-quiet")
        #expect(!DashboardModel.isAllQuiet(widgets: [DashboardWidget(id: "x", title: "t", detail: "d",
                                                                     destination: "send", systemImage: "x")],
                                           scheduleInstalled: true))
        #expect(DashboardModel.allQuietText(summary: summary { $0.waiting = 4 },
                                            schedule: ScheduleFacts(dailyAt: "09:00", send: true, inbox: true, limit: 20))
                == "All quiet — 4 requests sent and waiting. The Mac checks your mailbox daily at 09:00.")
    }

    @Test("quick actions are bare and inbox needs mail.json")
    func quickActionsAreBareAndInboxNeedsMailJSON() {
        #expect(DashboardModel.quickActions(mail: MailFacts()).map(\.argv) == [["auto"]])
        #expect(DashboardModel.quickActions(mail: MailFacts(exists: true)).map(\.argv)
                == [["auto"], ["inbox"]], "D10: bare argv, inbox only once mail.json exists")
    }

    @Test("overview stats run in lifecycle order with tone by action needed")
    func overviewStatsAreRawCounts() {
        let stats = DashboardModel.overviewStats(summary: summary {
            $0.waiting = 4; $0.overdue = 2; $0.drafts = 3; $0.answerMailCount = 1
            $0.finished = 5; $0.total = 20
        })
        #expect(stats.map(\.id) == ["drafts", "waiting", "overdue", "finished", "total"],
                "drafts, waiting, overdue, finished, total: the letter's life")
        #expect(stats.first { $0.id == "drafts" }?.value == 4, "drafts tile counts the whole send queue")
        #expect(stats.first { $0.id == "overdue" }?.tone == .attention)
        #expect(stats.first { $0.id == "drafts" }?.tone == .action)
        #expect(stats.first { $0.id == "finished" }?.tone == .success)
        let quiet = DashboardModel.overviewStats(summary: summary { $0.waiting = 4 })
        #expect(quiet.allSatisfy { $0.tone == .neutral || $0.tone == .success },
                "no overdue or drafts: nothing needs action")
    }

    @Test("topline chips omit zero and sort descending")
    func toplineChipsOmitZeroAndSortDescending() {
        let chips = DashboardModel.toplineChips(summary: summary {
            $0.byPhrase = ["sent, waiting": 2, "letter written, not sent": 5, "they say deleted": 1]
        })
        #expect(chips.map(\.phrase) == ["letter written, not sent", "sent, waiting", "they say deleted"])
    }
}
