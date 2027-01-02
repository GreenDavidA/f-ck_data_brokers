import Foundation
import Testing
@testable import FDBApp

// The native draft review: .eml parsing, the waiting selection from
// state.json, and the open links — pure decisions, no disk.

@Test("an .eml parses into headers and body, CRLF included")
func testParseEMLReadsHeadersAndBody() {
    let parsed = Drafts.parseEML(
        "From: spokeo@optout.example.com\r\nTo: broker@example.com\r\nSubject: Please delete my data\r\n\r\nDear Broker,\r\nPlease delete me.\r\n")
    #expect(parsed?.from == "spokeo@optout.example.com")
    #expect(parsed?.to == "broker@example.com")
    #expect(parsed?.subject == "Please delete my data")
    #expect(parsed?.body == "Dear Broker,\nPlease delete me.\n")
}

@Test("an .eml without headers is not a draft")
func testParseEMLRejectsMissingHeaders() {
    #expect(Drafts.parseEML("no headers here\n\nbody") == nil)
}

@Test("the waiting selection takes email drafts and follow-ups only")
func testBuildSelectsWaitingDrafts() throws {
    let json = """
    {"profile": {"name": "Avery", "email": "avery@example.com"},
     "brokers": {"b1": {"name": "Broker One", "email": "one@example.com"},
                 "b2": {"name": "Broker Two", "email": "two@example.com"}},
     "requests": {
       "req-1": {"ref": "req-1", "broker": "b1", "state": "draft", "subject": "S1", "body": "B1"},
       "req-2": {"ref": "req-2", "broker": "b2", "state": "draft", "via": "form", "subject": "SF", "body": "BF"},
       "req-3": {"ref": "req-3", "broker": "b2", "state": "sent", "subject": "S3", "body": "B3"}},
     "mail": [{"ref": "req-3", "label": "reminder", "subject": "SR", "body": "BR"}]}
    """
    let state = try JSONDecoder().decode(FDBState.self, from: Data(json.utf8))
    let eml = ["req-1-request.eml": "From: alias@optout.example.com\nTo: one@example.com\nSubject: S1\n\nB1\n",
               "req-3-reminder.eml": "From: avery@example.com\nTo: two@example.com\nSubject: SR\n\nBR\n"]
    let result = Drafts.build(state: state, eml: eml)
    #expect(result.letters.map(\.ref) == ["req-1", "req-3"], "form drafts and sent first letters stay out")
    #expect(result.letters.first?.from == "alias@optout.example.com", "the .eml From wins over the profile email")
    #expect(!result.letters.first!.fromIsStandard, "a per-broker alias From is not the standard one")
    #expect(result.letters.last?.fromIsStandard == true, "the profile address itself is standard")
    #expect(result.letters.last?.sentReference == "req-3:reminder")
    #expect(result.letters.first?.sentReference == "req-1")
}

@Test("without an .eml the state fallback still shows the letter")
func testBuildFallsBackToStateWhenTheEMLIsMissing() throws {
    let json = """
    {"profile": {"email": "avery@example.com"},
     "brokers": {"b1": {"name": "Broker One", "email": "one@example.com"}},
     "requests": {"req-1": {"ref": "req-1", "broker": "b1", "state": "draft", "subject": "S1", "body": "B1"}}}
    """
    let state = try JSONDecoder().decode(FDBState.self, from: Data(json.utf8))
    let result = Drafts.build(state: state, eml: [:])
    #expect(result.letters.count == 1)
    #expect(result.letters.first?.to == "one@example.com")
    #expect(result.letters.first?.from == "avery@example.com")
}

@Test("a short letter travels whole in the mailto link")
func testMailtoCarriesShortLettersWhole() {
    let link = Drafts.mailto(to: "one@example.com", subject: "Delete me", body: "Please delete me.")
    #expect(!link.needsPaste)
    #expect(link.url.absoluteString.hasPrefix("mailto:one%40example.com?subject=Delete%20me&body="))
}

@Test("a long letter drops the body from the mailto link")
func testMailtoDropsLongBodies() {
    let link = Drafts.mailto(to: "one@example.com", subject: "Delete me", body: String(repeating: "x", count: 3000))
    #expect(link.needsPaste)
    #expect(!link.url.absoluteString.contains("body="))
}

@Test("the Gmail link carries address, subject and body")
func testGmailURLCarriesTheLetter() {
    let url = Drafts.gmailURL(to: "one@example.com", subject: "Delete me", body: "Please delete me.")
    #expect(url.absoluteString.hasPrefix("https://mail.google.com/mail/?view=cm&fs=1&to=one%40example.com&su=Delete%20me&body="))
}
