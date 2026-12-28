// The design layer: every screen must carry its own sidebar/header symbol (not the group icon),
// so a command is identifiable by sight.

import XCTest
@testable import FDBApp

final class DesignTests: XCTestCase {

    func test_every_screen_has_a_distinct_symbol() {
        let icons = Catalog.screens.map { ScreenIcon.forID($0.id) }
        XCTAssertEqual(icons.count, Catalog.screens.count)
        XCTAssertFalse(icons.contains(""))
        XCTAssertEqual(Set(icons).count, icons.count, "each screen's symbol must be its own")
    }

    func test_unknown_ids_fall_back_to_a_document() {
        XCTAssertEqual(ScreenIcon.forID("no-such-screen"), "doc")
    }
}
