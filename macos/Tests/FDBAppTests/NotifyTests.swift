// Notifications come from the record diff, not from any --json output:
// raw counts before and after a run, nothing re-derived.
//
// Swift Testing: pure decision type only, no Config or I/O.

import Testing
@testable import FDBApp

@Suite("Notify")
struct NotifyTests {

    private func summary(_ mutate: (inout Summary) -> Void) -> Summary {
        var value = Summary()
        mutate(&value)
        return value
    }

    @Test("changes report sent and refused together")
    func changesReportSentAndRefusedTogether() {
        let changes = Notify.changes(before: summary { _ in },
                                     after: summary { $0.sentCount = 3; $0.refusedCount = 1 })
        #expect(changes.map(\.title) == ["3 letters sent, 1 refused"])
    }

    @Test("changes report replies and notices")
    func changesReportRepliesAndNotices() {
        let changes = Notify.changes(before: summary { $0.answerMailCount = 1; $0.unreadNotices = 0 },
                                     after: summary { $0.answerMailCount = 3; $0.unreadNotices = 1 })
        #expect(changes.map(\.title) == ["2 new broker replies", "A run needs you"])
    }

    @Test("changes quiet when nothing moved")
    func changesQuietWhenNothingMoved() {
        #expect(Notify.changes(before: summary { $0.sentCount = 2 },
                               after: summary { $0.sentCount = 2 }).isEmpty)
        #expect(Notify.changes(before: summary { _ in },
                               after: summary { $0.drafts = 5 }).isEmpty,
                "drafts written alone do not notify")
    }
}
