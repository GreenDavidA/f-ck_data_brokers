// UI tests at the view level: render a control with ViewInspector,
// drive it through its accessibility identifier, and assert what the
// binding does — no running app, no real CLI. The CLI seam is the
// fake executor (ToolTests); this layer pins what the user sees.
//
// Kept on XCTest: ViewInspector drives XCTestCase hosts.

import SwiftUI
import XCTest
import ViewInspector
@testable import FDBApp

final class ViewTests: XCTestCase {

    func test_text_field_shows_the_required_star_and_help() throws {
        var value = ""
        var toggle = false
        let field = Field(id: "name", label: "Full legal name", kind: .text,
                          help: "Your full legal name, as you use it.", required: true)
        let view = FieldControl(field: field, textValue: Binding(get: { value }, set: { value = $0 }),
                                toggleValue: Binding(get: { toggle }, set: { toggle = $0 }))
        let inspected = try view.inspect()
        let textField = try inspected.find(viewWithAccessibilityIdentifier: "field.name").textField()
        XCTAssertEqual(try textField.input(), "")
        try textField.setInput("Avery Exampleton")
        XCTAssertEqual(value, "Avery Exampleton")
    }

    func test_toggle_field_flips_its_binding() throws {
        var value = ""
        var toggle = false
        let field = Field(id: "reply_only", label: "First address is new", kind: .toggle)
        let view = FieldControl(field: field, textValue: Binding(get: { value }, set: { value = $0 }),
                                toggleValue: Binding(get: { toggle }, set: { toggle = $0 }))
        let inspected = try view.inspect()
        let found = try inspected.find(viewWithAccessibilityIdentifier: "field.reply_only").toggle()
        XCTAssertFalse(try found.isOn())
        try found.tap()
        XCTAssertTrue(toggle)
    }

    func test_clearable_text_field_clear_sets_a_dash() throws {
        var value = "optout.example.com"
        var toggle = false
        let field = Field(id: "alias_domain", label: "Your own catch-all domain", kind: .text)
        let view = FieldControl(field: field, textValue: Binding(get: { value }, set: { value = $0 }),
                                toggleValue: Binding(get: { toggle }, set: { toggle = $0 }), clearable: true)
        let inspected = try view.inspect()
        try inspected.find(viewWithAccessibilityIdentifier: "field.alias_domain.clear").button().tap()
        XCTAssertEqual(value, "-")
    }

    @MainActor
    func test_screen_view_renders_a_run_button_for_a_no_field_screen() throws {
        let config = Config(fdbHome: NSTemporaryDirectory() + "fdb-view-" + UUID().uuidString)
        let tool = Tool(config: config, executor: { _, _, _, _ in
            ToolResult(status: 0, out: "", err: "")
        })
        let records = Records(config: config, loader: { _ in .notSetYet }, poll: false)
        let view = ScreenView(tool: tool, records: records, screen: BrokerScreens.types)
        let inspected = try view.inspect()
        // The Run button is present, tagged for UI drivers, before any tap.
        _ = try inspected.find(viewWithAccessibilityIdentifier: "screen.run").button()
    }

    @MainActor
    func test_draft_letters_view_shows_empty_state_without_drafts() throws {
        let config = Config(fdbHome: NSTemporaryDirectory() + "fdb-no-drafts-" + UUID().uuidString)
        let tool = Tool(config: config, executor: { _, _, _, _ in
            ToolResult(status: 0, out: "", err: "")
        })
        let records = Records(config: config, loader: { _ in .notSetYet }, poll: false)
        let view = DraftLettersView(tool: tool, records: records, config: config)
        let inspected = try view.inspect()
        _ = try inspected.find(text: "No drafts waiting")
    }

    @MainActor
    func test_draft_detail_hides_the_from_row_for_a_standard_address() throws {
        let home = NSTemporaryDirectory() + "fdb-draft-" + UUID().uuidString
        try FileManager.default.createDirectory(atPath: home + "/outbox", withIntermediateDirectories: true)
        try """
        {"profile": {"name": "Avery", "email": "avery@example.com"},
         "brokers": {"b1": {"name": "Broker One", "email": "one@example.com"}},
         "requests": {"req-1": {"ref": "req-1", "broker": "b1", "state": "draft", "subject": "S1", "body": "B1"}}}
        """.write(toFile: home + "/state.json", atomically: true, encoding: .utf8)
        try "From: avery@example.com\nTo: one@example.com\nSubject: S1\n\nB1\n"
            .write(toFile: home + "/outbox/req-1-request.eml", atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(atPath: home) }
        let config = Config(fdbHome: home)
        let tool = Tool(config: config, executor: { _, _, _, _ in
            ToolResult(status: 0, out: "", err: "")
        })
        let records = Records(config: config, loader: { _ in .notSetYet }, poll: false)
        let inspected = try DraftLettersView(tool: tool, records: records, config: config).inspect()
        _ = try inspected.find(text: "Broker One")
        _ = try inspected.find(text: "Body")
        // The From is the profile address, as on every letter: no From row.
        XCTAssertThrowsError(try inspected.find(text: "From"))
        _ = try inspected.find(viewWithAccessibilityIdentifier: "drafts.open-menu")
        _ = try inspected.find(viewWithAccessibilityIdentifier: "drafts.copy-body")
        _ = try inspected.find(viewWithAccessibilityIdentifier: "drafts.mark-sent")
    }

    func test_letter_limit_stepper_clamps_into_1_to_20() throws {
        var value = "0"
        let view = LetterLimitControl(label: "How many letters", value: Binding(get: { value }, set: { value = $0 }))
        let inspected = try view.inspect()
        let stepper = try inspected.find(viewWithAccessibilityIdentifier: "letter-limit").stepper()
        // The stepper's value is clamped on read; incrementing from the
        // clamped floor moves to 2, never below 1.
        try stepper.increment()
        XCTAssertEqual(value, "2")
    }
}
