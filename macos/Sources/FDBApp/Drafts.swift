// The native review of the drafts `letters` wrote: a list of the
// waiting email drafts, each opened as From/To/Subject/body with
// native controls to open it in a mail app or Gmail, copy its parts,
// or record it as sent. The CLI still writes the drafts (the .eml
// files in outbox/ and the state.json entries); this view only reads
// them, and marking sent pipes the CLI's own `sent` command.
//
// Which drafts wait is read from state.json alone — requests still in
// draft state (email, not form) plus the queued follow-ups in
// state['mail'] — the same shape as records.unsent's first letters,
// without the CLI's regional-gating or app-avoided judgment, which
// Swift must not reimplement. An .eml file supplies From/To/subject/
// body when present (its From is the per-broker sender, which only
// the file knows); state.json supplies the fallback.

import AppKit
import Foundation
import SwiftUI

struct DraftLetter: Identifiable, Equatable, Sendable {
    let ref: String
    let label: String // "request" for a first letter, the follow-up label otherwise
    let brokerName: String
    let from: String
    let to: String
    let subject: String
    let body: String
    /// The From is the profile's own address — the same on every letter
    /// unless a catch-all alias domain gives each broker its own. The
    /// HTML page omits the From line in that case, and so does this.
    let fromIsStandard: Bool

    var id: String { ref + ":" + label }

    /// The reference `sent` takes: plain for a first letter, REF:LABEL
    /// for a follow-up, as tracker.mark_sent expects.
    var sentReference: String { label == "request" ? ref : ref + ":" + label }

    var kind: String {
        label == "request" ? "First letter"
            : label.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
    }
}

struct DraftsResult: Equatable {
    let letters: [DraftLetter]
    let simplelogin: Bool
}

enum Drafts {
    static func load(homeFolder: String) -> DraftsResult {
        guard let data = FileManager.default.contents(atPath: homeFolder + "/state.json"),
              let state = try? JSONDecoder().decode(FDBState.self, from: data) else {
            return DraftsResult(letters: [], simplelogin: false)
        }
        var eml: [String: String] = [:]
        if let names = try? FileManager.default.contentsOfDirectory(atPath: homeFolder + "/outbox") {
            for name in names where name.hasSuffix(".eml") {
                if let text = try? String(contentsOfFile: homeFolder + "/outbox/" + name, encoding: .utf8) {
                    eml[name] = text
                }
            }
        }
        return build(state: state, eml: eml)
    }

    static func build(state: FDBState, eml: [String: String]) -> DraftsResult {
        let requests = state.requests ?? [:]
        let brokers = state.brokers ?? [:]
        var expected: [(ref: String, label: String, request: FDBState.Request, fallback: (subject: String?, body: String?))] = []
        for request in requests.values {
            guard request.state == "draft", request.via != "form", let ref = request.ref, !ref.isEmpty else { continue }
            expected.append((ref, "request", request, (request.subject, request.body)))
        }
        for item in state.mail ?? [] {
            guard let ref = item.ref, let request = requests[ref], let label = item.label else { continue }
            expected.append((ref, label, request, (item.subject, item.body)))
        }
        let letters: [DraftLetter] = expected.compactMap { entry in
            let broker = brokers[entry.request.broker ?? ""]
            if let parsed = eml["\(entry.ref)-\(entry.label).eml"].flatMap(parseEML) {
                return DraftLetter(ref: entry.ref, label: entry.label,
                                   brokerName: broker?.name ?? entry.ref,
                                   from: parsed.from, to: parsed.to,
                                   subject: parsed.subject, body: parsed.body,
                                   fromIsStandard: parsed.from == state.profile?.email)
            }
            guard let subject = entry.fallback.subject, let body = entry.fallback.body,
                  let to = broker?.email, let from = state.profile?.email else { return nil }
            return DraftLetter(ref: entry.ref, label: entry.label,
                               brokerName: broker?.name ?? entry.ref,
                               from: from, to: to, subject: subject, body: body,
                               fromIsStandard: true)
        }
        return DraftsResult(
            letters: letters.sorted {
                $0.brokerName.lowercased() == $1.brokerName.lowercased()
                    ? ($0.ref, $0.label) < ($1.ref, $1.label)
                    : $0.brokerName.lowercased() < $1.brokerName.lowercased()
            },
            simplelogin: state.simplelogin ?? false)
    }

    /// The headers and body of a draft .eml file, as written by
    /// outbound.write_draft: plain 8-bit text, no Date or Message-ID.
    static func parseEML(_ text: String) -> (from: String, to: String, subject: String, body: String)? {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n").split(separator: "\n", omittingEmptySubsequences: false)
        var headers: [String: String] = [:]
        var currentKey: String? = nil
        var bodyStart = lines.count
        for (index, line) in lines.enumerated() {
            if line.isEmpty { bodyStart = index + 1; break }
            if line.hasPrefix(" ") || line.hasPrefix("\t") {
                if let key = currentKey { headers[key] = (headers[key] ?? "") + " " + line.trimmingCharacters(in: .whitespaces) }
                continue
            }
            if let colon = line.firstIndex(of: ":") {
                currentKey = String(line[..<colon]).lowercased()
                headers[currentKey!] = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            }
        }
        guard let from = headers["from"], let to = headers["to"], let subject = headers["subject"] else { return nil }
        return (from, to, subject, lines.dropFirst(bodyStart).joined(separator: "\n"))
    }

    // MARK: Open links, mirroring pages.mail_link / pages.gmail_link.

    private static func percentEncode(_ value: String) -> String {
        var out = ""
        for byte in value.utf8 {
            switch byte {
            case 65...90, 97...122, 48...57, 45, 95, 46, 126: // A-Z a-z 0-9 - _ . ~
                out.append(Character(UnicodeScalar(byte)))
            default:
                out += String(format: "%%%02X", byte)
            }
        }
        return out
    }

    /// The mailto: link behind "Open in my mail app", and whether the
    /// letter is too long for it (pages.MAILTO_LIMIT): then only the
    /// subject travels and the body is pasted by hand.
    static func mailto(to: String, subject: String, body: String) -> (url: URL, needsPaste: Bool) {
        let full = "mailto:" + percentEncode(to) + "?subject=" + percentEncode(subject)
            + "&body=" + percentEncode(body)
        if full.count <= 1900, let url = URL(string: full) { return (url, false) }
        return (URL(string: "mailto:" + percentEncode(to) + "?subject=" + percentEncode(subject))!, true)
    }

    static func gmailURL(to: String, subject: String, body: String) -> URL {
        URL(string: "https://mail.google.com/mail/?view=cm&fs=1&to=" + percentEncode(to)
            + "&su=" + percentEncode(subject) + "&body=" + percentEncode(body))!
    }
}

struct DraftLettersView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var records: Records
    @ObservedObject var config: Config

    @State private var result: DraftsResult
    @State private var selectedID: String?
    @State private var sentResult = ""
    /// A long letter's mailto link carries only the subject: opening it
    /// asks first, offering OK (open anyway) or Copy (paste by hand).
    @State private var showLongLetterConfirm = false

    /// Load eagerly, so the first render already lists the drafts;
    /// onAppear reloads after any state change.
    init(tool: Tool, records: Records, config: Config) {
        self.tool = tool
        self.records = records
        self.config = config
        let loaded = Drafts.load(homeFolder: config.homeFolder)
        _result = State(initialValue: loaded)
        _selectedID = State(initialValue: loaded.letters.first?.id)
    }

    private var selected: DraftLetter? {
        result.letters.first { $0.id == selectedID } ?? result.letters.first
    }

    var body: some View {
        Group {
            if result.letters.isEmpty {
                ContentUnavailableView("No drafts waiting", systemImage: "doc.text",
                                       description: Text("Write letters first — drafts appear here as soon as they are written."))
            } else {
                HStack(spacing: 0) {
                    List(result.letters, selection: $selectedID) { letter in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(letter.brokerName).font(.callout.weight(.semibold))
                                .lineLimit(1).truncationMode(.tail)
                            Text(letter.ref + " · " + letter.kind).font(.caption).foregroundStyle(.secondary)
                            Text(letter.subject).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .tag(letter.id)
                        .accessibilityIdentifier("draft." + letter.ref)
                    }
                    .frame(width: 230)
                    Divider()
                    if let letter = selected { detail(letter) }
                }
            }
        }
        .onAppear { loadLetters() }
        .onChange(of: records.load) { loadLetters() }
        .confirmationDialog("This letter is too long for some mail apps to open in one go.",
                            isPresented: $showLongLetterConfirm) {
            Button("OK") {
                if let letter = selected {
                    NSWorkspace.shared.open(Drafts.mailto(to: letter.to, subject: letter.subject, body: letter.body).url)
                }
            }
            Button("Copy") {
                if let letter = selected { copy(letter.body) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The link opens with only the subject. Copy the letter and paste it in, or press OK and paste it in if the body opens empty.")
        }
    }

    private func detail(_ letter: DraftLetter) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !letter.fromIsStandard {
                headerRow("From", letter.from, copyID: "from")
            }
            headerRow("To", letter.to, copyID: "to")
            headerRow("Subject", letter.subject, copyID: "subject")
            if result.simplelogin {
                Notice(kind: .warning, text: "SimpleLogin is on. Opening a draft manually sends directly to the broker — use Send, then record nothing here.")
            }
            HStack(spacing: 8) {
                Text("Body").font(.callout.weight(.semibold)).frame(width: 64, alignment: .leading)
                Spacer()
                Button("Copy") { copy(letter.body) }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("drafts.copy-body")
            }
            ScrollView {
                Text(letter.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(nsColor: .textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            if !sentResult.isEmpty {
                Notice(kind: .success, text: sentResult)
            }
            HStack(spacing: 10) {
                if !result.simplelogin {
                    Menu {
                        Button("My mail app") {
                            if Drafts.mailto(to: letter.to, subject: letter.subject, body: letter.body).needsPaste {
                                showLongLetterConfirm = true
                            } else {
                                NSWorkspace.shared.open(Drafts.mailto(to: letter.to, subject: letter.subject, body: letter.body).url)
                            }
                        }
                        .accessibilityIdentifier("drafts.open-mail")
                        Button("Gmail") {
                            NSWorkspace.shared.open(Drafts.gmailURL(to: letter.to, subject: letter.subject, body: letter.body))
                        }
                        .accessibilityIdentifier("drafts.open-gmail")
                    } label: {
                        Label("Open in", systemImage: "chevron.down")
                            .padding(.horizontal, 8)
                            .frame(minWidth: 128)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("drafts.open-menu")
                }
                Spacer()
                Button("I sent it") { markSent(letter) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("drafts.mark-sent")
                    .disabled(tool.busy)
            }
        }
        .padding(12)
    }

    private func headerRow(_ label: String, _ value: String, copyID: String) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.callout.weight(.semibold)).frame(width: 64, alignment: .leading)
            Text(value).font(.callout).textSelection(.enabled)
            Spacer()
            Button("Copy") { copy(value) }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("drafts.copy-" + copyID)
        }
    }

    private func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }

    private func loadLetters() {
        result = Drafts.load(homeFolder: config.homeFolder)
        if selectedID == nil || !result.letters.contains(where: { $0.id == selectedID }) {
            selectedID = result.letters.first?.id
        }
    }

    private func markSent(_ letter: DraftLetter) {
        let built = LetterScreens.recordSent.build(
            Values(text: ["refs": letter.sentReference], toggles: [:]), records.facts)
        Task {
            let run = await tool.run(built.argv, stdin: built.stdin)
            records.refresh()
            loadLetters()
            sentResult = run.ok ? "Recorded as sent: \(letter.sentReference)"
                : "It stopped (exit \(run.status)) — its words are in the Log."
        }
    }
}
