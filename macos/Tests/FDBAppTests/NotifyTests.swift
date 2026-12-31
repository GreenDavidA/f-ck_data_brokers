// Notifications come from the record diff, not from any --json output:
// raw counts before and after a run, nothing re-derived.

import XCTest
@testable import FDBApp

final class NotifyTests: XCTestCase {

    private func summary(_ mutate: (inout Summary) -> Void) -> Summary {
        var value = Summary()
        mutate(&value)
        return value
    }

    func test_changes_report_sent_and_refused_together() {
        let changes = Notify.changes(before: summary { _ in },
                                     after: summary { $0.sentCount = 3; $0.refusedCount = 1 })
        XCTAssertEqual(changes.map(\.title), ["3 letters sent, 1 refused"])
    }

    func test_changes_report_replies_and_notices() {
        let changes = Notify.changes(before: summary { $0.answerMailCount = 1; $0.unreadNotices = 0 },
                                     after: summary { $0.answerMailCount = 3; $0.unreadNotices = 1 })
        XCTAssertEqual(changes.map(\.title), ["2 new broker replies", "A run needs you"])
    }

    func test_changes_quiet_when_nothing_moved() {
        XCTAssertTrue(Notify.changes(before: summary { $0.sentCount = 2 },
                                 after: summary { $0.sentCount = 2 }).isEmpty)
        XCTAssertTrue(Notify.changes(before: summary { _ in },
                                 after: summary { $0.drafts = 5 }).isEmpty,
                      "drafts written alone do not notify")
    }
}
