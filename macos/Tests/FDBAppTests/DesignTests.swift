// The design layer: every screen must carry its own sidebar/header symbol (not the group icon),
// so a command is identifiable by sight.
//
// Swift Testing: pure, no Config or I/O.

import Testing
@testable import FDBApp

@Suite("Design")
struct DesignTests {

    @Test("every screen has a distinct symbol")
    func everyScreenHasADistinctSymbol() {
        let icons = Catalog.screens.map { ScreenIcon.forID($0.id) }
        #expect(icons.count == Catalog.screens.count)
        #expect(!icons.contains(""))
        #expect(Set(icons).count == icons.count, "each screen's symbol must be its own")
    }

    @Test("unknown ids fall back to a document")
    func unknownIDsFallBackToADocument() {
        #expect(ScreenIcon.forID("no-such-screen") == "doc")
    }
}
