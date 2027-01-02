// DashboardView rendering over mocked states: the Records loader is
// canned, and the mail/schedule facts are injected fakes, so each
// load state and widget condition renders without real records,
// a real mail.json, or a real LaunchAgent plist.
//
// Kept on XCTest: ViewInspector drives XCTestCase hosts.

import SwiftUI
import XCTest
import ViewInspector
@testable import FDBApp

final class DashboardViewTests: XCTestCase {

    @MainActor
    private func makeView(load: RecordsLoad, mail: MailFacts = MailFacts(),
                          scheduleInstalled: Bool = false,
                          schedule: ScheduleFacts? = nil) -> DashboardView {
        let config = Config(fdbHome: NSTemporaryDirectory() + "fdb-dash-" + UUID().uuidString)
        let tool = Tool(config: config, executor: { _, _, _, _ in
            ToolResult(status: 0, out: "", err: "")
        })
        let records = Records(config: config, loader: { _ in load }, poll: false)
        return DashboardView(tool: tool, records: records, config: config,
                             navigate: { _ in },
                             mailLoader: { _ in mail },
                             scheduleLoader: { _ in schedule },
                             scheduleInstalledAt: { _ in scheduleInstalled })
    }

    private func loadedSummary(_ mutate: (inout Summary) -> Void) -> RecordsLoad {
        var summary = Summary()
        summary.name = "Avery Exampleton"
        summary.email = "avery@example.com"
        summary.hasProfile = true
        summary.placeValid = true
        summary.hasList = true
        summary.brokers = 10
        mutate(&summary)
        return .loaded(summary)
    }

    @MainActor
    func test_no_records_state_shows_the_empty_state() throws {
        let inspected = try makeView(load: .notSetYet).inspect()
        _ = try inspected.find(text: "No records yet")
    }

    @MainActor
    func test_unreadable_state_shows_the_failure() throws {
        let inspected = try makeView(load: .unreadable("state.json could not be decoded.")).inspect()
        _ = try inspected.find(text: "The records cannot be read")
    }

    @MainActor
    func test_busy_state_shows_stats_and_attention_widgets() throws {
        let view = makeView(load: loadedSummary {
            $0.waiting = 4; $0.overdue = 2; $0.drafts = 3; $0.formsWaiting = 1; $0.total = 20
        })
        let inspected = try view.inspect()
        _ = try inspected.find(viewWithAccessibilityIdentifier: "dashboard.stat.waiting")
        _ = try inspected.find(viewWithAccessibilityIdentifier: "dashboard.stat.overdue")
        _ = try inspected.find(viewWithAccessibilityIdentifier: "dashboard.stat.drafts")
        _ = try inspected.find(text: "Chase the late ones")
        _ = try inspected.find(viewWithAccessibilityIdentifier: "dashboard.widget.chase")
        _ = try inspected.find(viewWithAccessibilityIdentifier: "dashboard.widget.send-queue")
        _ = try inspected.find(viewWithAccessibilityIdentifier: "dashboard.widget.forms")
        _ = try inspected.find(text: "Requests by state")
        XCTAssertThrowsError(try inspected.find(text: "All quiet"))
    }

    @MainActor
    func test_quiet_state_shows_all_quiet_and_no_widgets() throws {
        let view = makeView(load: loadedSummary { $0.waiting = 4; $0.total = 4 },
                            mail: MailFacts(exists: true, remember: true, transport: "smtp"),
                            scheduleInstalled: true,
                            schedule: ScheduleFacts(dailyAt: "09:00", send: true, inbox: true, limit: 20))
        let inspected = try view.inspect()
        _ = try inspected.find(text: "All quiet")
        XCTAssertThrowsError(try inspected.find(text: "Needs attention"))
    }
}
