// Decoder corrections, pinned against the CLI functions they mirror: tracker.waiting_for_reply,
// records.forms_waiting, tracker.request_states, tracker.needs_letters_warning. Fixtures are
// state.json-shaped captures; the golden fixture is a real sandboxed CLI run (setup + add + letters).

import XCTest
@testable import FDBApp

final class RecordsTests: XCTestCase {

    private func decode(_ json: String) throws -> FDBState {
        try JSONDecoder().decode(FDBState.self, from: Data(json.utf8))
    }

    private func fixture() throws -> Summary {
        let past = Int(Date().timeIntervalSince1970 - 86_400)
        let future = Int(Date().timeIntervalSince1970 + 86_400)
        let json = """
        {"profile": {"name": "Avery Exampleton", "email": "avery@example.com", "place": "oregon"},
         "letters_warning_accepted": false,
         "skip": ["b4"],
         "brokers": {
           "b1": {"name": "Broker One", "email": "one@example.com"},
           "b2": {"name": "Unseen Broker", "email": "two@example.com", "unseen": true},
           "b3": {"name": "Left Out", "email": "three@example.com", "left_out": true},
           "b4": {"name": "Skipped", "email": "four@example.com"},
           "tel-foo": {"name": "Carrier", "email": "tel@example.com"},
           "me-abc": {"name": "Hand Added", "email": "hand@example.com"}
         },
         "requests": {
           "req-sent-overdue": {"ref": "req-sent-overdue", "broker": "b1", "state": "sent", "sent_at": \(past), "due_at": \(past)},
           "req-ack-overdue": {"ref": "req-ack-overdue", "broker": "b1", "state": "acknowledged", "sent_at": \(past), "due_at": \(past)},
           "req-answered-mail": {"ref": "req-answered-mail", "broker": "b1", "state": "answered", "sent_at": \(past), "due_at": \(past)},
           "req-suppressed-overdue": {"ref": "req-suppressed-overdue", "broker": "b1", "state": "suppressed", "sent_at": \(past), "due_at": \(past)},
           "req-suppressed-tel": {"ref": "req-suppressed-tel", "broker": "tel-foo", "state": "suppressed", "sent_at": \(past), "due_at": \(past)},
           "req-suppressed-form": {"ref": "req-suppressed-form", "broker": "b1", "state": "suppressed", "via": "form", "sent_at": \(past), "due_at": \(past)},
           "req-sent-skip": {"ref": "req-sent-skip", "broker": "b4", "state": "sent", "sent_at": \(past), "due_at": \(past)},
           "req-sent-leftout": {"ref": "req-sent-leftout", "broker": "b3", "state": "sent", "sent_at": \(past), "due_at": \(past)},
           "req-sent-future": {"ref": "req-sent-future", "broker": "b1", "state": "sent", "sent_at": \(past), "due_at": \(future)},
           "req-draft": {"ref": "req-draft", "broker": "b1", "state": "draft", "sent_at": 0, "due_at": 0},
           "req-draft-form": {"ref": "req-draft-form", "broker": "b1", "state": "draft", "via": "form", "sent_at": 0, "due_at": 0},
           "req-form-state": {"ref": "req-form-state", "broker": "b1", "state": "form", "sent_at": 0, "due_at": 0},
           "req-form-skip": {"ref": "req-form-skip", "broker": "b4", "state": "form", "sent_at": 0, "due_at": 0},
           "req-form-leftout": {"ref": "req-form-leftout", "broker": "b3", "state": "form", "sent_at": 0, "due_at": 0},
           "req-refused": {"ref": "req-refused", "broker": "b1", "state": "refused", "sent_at": \(past), "due_at": \(past)},
           "req-bounced": {"ref": "req-bounced", "broker": "b1", "state": "bounced", "sent_at": \(past), "due_at": \(past)},
           "req-idwall": {"ref": "req-idwall", "broker": "b1", "state": "id_wall", "sent_at": 0, "due_at": 0},
           "req-done": {"ref": "req-done", "broker": "b1", "state": "done", "sent_at": \(past), "due_at": \(past)},
           "req-answered-plain": {"ref": "req-answered-plain", "broker": "b1", "state": "answered", "sent_at": \(past), "due_at": \(past)},
           "req-unseen": {"ref": "req-unseen", "broker": "b2", "state": "sent", "sent_at": \(past), "due_at": \(future)}
         },
         "mail": [
           {"ref": "req-answered-mail", "label": "answer-form_broken"},
           {"ref": "req-unseen", "label": "reminder"}
         ]}
        """
        return StateSummary.summarize(try decode(json))
    }

    func test_overdue_counts_waiting_for_reply_minus_skip_and_left_out() throws {
        let summary = try fixture()
        // sent + acknowledged + two answered + non-settling suppressed, past due; skip, left_out and future excluded
        XCTAssertEqual(summary.overdue, 5)
        XCTAssertEqual(summary.waiting, 9, "waiting_for_reply: sent, acknowledged, answered, non-settling suppressed")
    }

    func test_forms_waiting_excludes_skip_and_left_out() throws {
        let summary = try fixture()
        XCTAssertEqual(summary.formsWaiting, 2, "draft via form and state form; skip and left_out excluded")
        XCTAssertEqual(summary.drafts, 1, "email drafts only: state draft with via != form")
    }

    func test_state_phrase_overlays_mirror_request_states() throws {
        let summary = try fixture()
        XCTAssertEqual(summary.byPhrase["form sheet written, not submitted"], 1)
        XCTAssertEqual(summary.byPhrase["answer written, not sent"], 1, "answered + answer-* mail queued")
        XCTAssertEqual(summary.byPhrase["you answered their excuse"], 1, "answered with no answer-* mail")
        XCTAssertEqual(summary.byPhrase["they say opted out"], 1, "suppressed to a tel- broker")
        XCTAssertEqual(summary.byPhrase["opted out, deletion unconfirmed"], 2, "suppressed to email and form requests")
        XCTAssertEqual(summary.byPhrase["off the list, no further requests"], 2, "sent and form requests to a left_out broker")
        XCTAssertEqual(summary.byPhrase["they say deleted"], 1)
    }

    func test_counts_for_troubled_finished_and_held() throws {
        let summary = try fixture()
        XCTAssertEqual(summary.total, 20)
        XCTAssertEqual(summary.refusedCount, 1)
        XCTAssertEqual(summary.bouncedCount, 1)
        XCTAssertEqual(summary.idWallCount, 1)
        XCTAssertEqual(summary.finished, 3, "done + suppressed that settles (tel, form)")
        XCTAssertEqual(summary.answerMailCount, 1)
        XCTAssertEqual(summary.heldCount, 1, "queued mail joining an unseen broker (D9)")
        XCTAssertEqual(summary.sentCount, 14)
        XCTAssertTrue(summary.hasProfile)
        XCTAssertTrue(summary.placeValid)
        XCTAssertTrue(summary.hasList, "non-me- brokers are present")
        XCTAssertFalse(summary.warningNeeded, "a non-regional letter has gone out")
    }

    func test_warning_needed_ignores_drafts_and_regional_batches() throws {
        let past = Int(Date().timeIntervalSince1970 - 86_400)
        let draftOnly = """
        {"profile": {"name": "A", "place": "oregon"}, "brokers": {},
         "requests": {"r1": {"ref": "r1", "broker": "b1", "state": "draft", "sent_at": 0}},
         "mail": []}
        """
        XCTAssertTrue(StateSummary.summarize(try decode(draftOnly)).warningNeeded,
                      "sent_at 0 is a draft, not a sent letter")
        let batchOnly = """
        {"profile": {"name": "A", "place": "oregon"}, "brokers": {},
         "requests": {"r1": {"ref": "r1", "broker": "b1", "state": "sent", "sent_at": \(past), "regional_batch": true}},
         "mail": []}
        """
        XCTAssertTrue(StateSummary.summarize(try decode(batchOnly)).warningNeeded,
                      "a one-time regional batch grants no ongoing consent")
    }

    func test_golden_fixture_from_a_sandboxed_cli_run() throws {
        var root = URL(fileURLWithPath: #filePath)
        root = root.deletingLastPathComponent()  // Tests/FDBAppTests
        let data = try Data(contentsOf: root.appendingPathComponent("Fixtures/golden-drafts.json"))
        let summary = StateSummary.summarize(try JSONDecoder().decode(FDBState.self, from: data))
        XCTAssertEqual(summary.name, "Avery Exampleton")
        XCTAssertEqual(summary.place, "oregon")
        XCTAssertTrue(summary.placeValid)
        XCTAssertEqual(summary.brokers, 2)
        XCTAssertFalse(summary.hasList, "both brokers are me- hand-adds")
        XCTAssertEqual(summary.drafts, 2, "setup + add + letters wrote two drafts")
        XCTAssertFalse(summary.warningNeeded, "the letters run answered the warning")
    }

    func test_summarize_collects_profile_emails_first_then_others() throws {
        let summary = StateSummary.summarize(try decode("""
        {"profile": {"name": "Avery", "email": "avery@example.com",
                     "email2": "avery2@example.com, avery@example.com,  avery3@example.com",
                     "place": "oregon"}, "requests": {}, "brokers": {}}
        """))
        XCTAssertEqual(summary.email, "avery@example.com")
        XCTAssertEqual(summary.emails, ["avery@example.com", "avery2@example.com", "avery3@example.com"])
    }

    func test_summarize_carries_the_saved_location_for_prefilling() throws {
        let summary = StateSummary.summarize(try decode("""
        {"profile": {"name": "Avery", "email": "avery@example.com", "city": "Salem",
                     "region": "Oregon", "country": "United States", "place": "oregon",
                     "alias_domain": "optout.example.com", "reply_only": true}}
        """))
        XCTAssertEqual(summary.city, "Salem")
        XCTAssertEqual(summary.region, "Oregon")
        XCTAssertEqual(summary.country, "United States")
        XCTAssertEqual(summary.aliasDomain, "optout.example.com")
        XCTAssertTrue(summary.replyOnly)
    }

    func test_summarize_without_others_has_only_the_first() throws {
        let summary = StateSummary.summarize(try decode("""
        {"profile": {"name": "Avery", "email": "avery@example.com", "place": "oregon"}}
        """))
        XCTAssertEqual(summary.emails, ["avery@example.com"])
    }

    // MARK: StateFileLoader and the Records loader seam

    func test_state_file_loader_distinguishes_missing_unreadable_and_loaded() throws {
        let missing = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("missing-\(UUID().uuidString).json")
        if case .notSetYet = StateFileLoader.load(fromPath: missing) {
        } else {
            XCTFail("a missing state.json is notSetYet")
        }

        let garbage = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("garbage-\(UUID().uuidString).json")
        try "not json".write(toFile: garbage, atomically: true, encoding: .utf8)
        if case .unreadable = StateFileLoader.load(fromPath: garbage) {
        } else {
            XCTFail("an unparseable state.json is unreadable, never a crash")
        }

        let valid = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("valid-\(UUID().uuidString).json")
        try #"{"profile": {"name": "Avery", "place": "oregon"}}"#
            .write(toFile: valid, atomically: true, encoding: .utf8)
        if case .loaded(let summary) = StateFileLoader.load(fromPath: valid) {
            XCTAssertEqual(summary.name, "Avery")
            XCTAssertTrue(summary.placeValid)
        } else {
            XCTFail("a readable state.json loads")
        }
    }

    @MainActor
    func test_records_reads_through_the_injected_loader_without_polling() {
        final class LoaderBox {
            var result: RecordsLoad = .notSetYet
        }
        let box = LoaderBox()
        let config = Config()
        config.fdbHome = NSTemporaryDirectory() + "fdb-home-\(UUID().uuidString)"
        let records = Records(config: config, loader: { _ in box.result }, poll: false)
        if case .notSetYet = records.load {
        } else {
            XCTFail("the loader's first answer is used")
        }
        XCTAssertEqual(records.lastRead, Date.distantPast, "nothing loaded yet")

        var summary = Summary()
        summary.hasProfile = true
        summary.warningNeeded = true
        box.result = .loaded(summary)
        records.refresh()
        if case .loaded = records.load {
        } else {
            XCTFail("refresh re-reads through the loader")
        }
        XCTAssertEqual(records.facts, Facts(hasProfile: true, warningNeeded: true))
        XCTAssertGreaterThan(records.lastRead, Date.distantPast)
    }
}
