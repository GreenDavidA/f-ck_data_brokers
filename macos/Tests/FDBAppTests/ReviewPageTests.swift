import Foundation
import Testing
@testable import FDBApp

@Test("Review page state is ready only when the send page exists")
func testReviewPageStateReadyOnlyWhenTheFileExists() throws {
    let dir = NSTemporaryDirectory() + "fdb-review-" + UUID().uuidString
    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: dir) }
    let page = URL(fileURLWithPath: dir + "/send.html")

    #expect(ReviewPageState.load(fileURL: page) == .missing,
            "no page until letters writes one")

    try "<html></html>".write(toFile: page.path, atomically: true, encoding: .utf8)
    #expect(ReviewPageState.load(fileURL: page) == .ready(page),
            "an existing page is ready to show")
}
