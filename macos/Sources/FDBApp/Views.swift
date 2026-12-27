// The window: a dashboard over the tool's own records, buttons that run the tool's own commands, and the words
// of the last runs. Nothing here invents a workflow — every action is a command a person could type.

import SwiftUI

struct ContentView: View {
    @StateObject private var tool: Tool
    @StateObject private var records: Records
    @StateObject private var config: Config

    init(config: Config) {
        _config = StateObject(wrappedValue: config)
        _tool = StateObject(wrappedValue: Tool(config: config))
        _records = StateObject(wrappedValue: Records(config: config))
    }

    var body: some View {
        TabView {
            DashboardView(records: records, config: config)
                .tabItem { Label("Dashboard", systemImage: "chart.bar") }
            ActionsView(tool: tool, records: records)
                .tabItem { Label("Actions", systemImage: "paperplane") }
            ScheduleView(tool: tool)
                .tabItem { Label("Schedule", systemImage: "calendar") }
            LogView(tool: tool)
                .tabItem { Label("Log", systemImage: "text.alignleft") }
        }
        .padding()
        .frame(minWidth: 640, minHeight: 480)
        .task { Notify.askPermission() }
    }
}

struct DashboardView: View {
    @ObservedObject var records: Records
    @ObservedObject var config: Config

    var body: some View {
        ScrollView {
            switch records.load {
            case .notSetYet:
                VStack(alignment: .leading, spacing: 8) {
                    Text("No records yet.").font(.title2.bold())
                    Text("Run the tool once in a terminal (setup, then letters), or point this app at your records in Settings. The dashboard reads the same state.json the CLI keeps — it never changes anything by itself.")
                }
            case .unreadable(let why):
                VStack(alignment: .leading, spacing: 8) {
                    Text("The records cannot be read.").font(.title2.bold())
                    Text(why)
                    Text("Checked " + config.stateFile)
                }
            case .loaded(let summary):
                VStack(alignment: .leading, spacing: 14) {
                    Text(summary.name.isEmpty ? "Your requests" : summary.name).font(.title.bold())
                    if !summary.email.isEmpty {
                        HStack(spacing: 6) {
                            Text(summary.email).foregroundStyle(.secondary)
                            if summary.plusTag {
                                Text("+ tagging on").font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(.green.opacity(0.25), in: Capsule())
                            }
                        }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 10)], spacing: 10) {
                        card("Requests", String(summary.total))
                        card("Written, not sent", String(summary.drafts))
                        card("Sent, waiting", String(summary.waiting))
                        card("Overdue", String(summary.overdue), summary.overdue > 0 ? .red : nil)
                        card("They say finished", String(summary.finished))
                        card("Refused or bounced", String(summary.troubled), summary.troubled > 0 ? .orange : nil)
                        card("Answers queued", String(summary.mailWaiting))
                        card("Brokers on the list", String(summary.brokers))
                    }
                    if summary.unreadNotices > 0 {
                        Label("\(summary.unreadNotices) notice(s) kept for you when a scheduled run stopped partway — run \"inbox\" to see them.", systemImage: "exclamationmark.bubble")
                            .foregroundStyle(.orange)
                    }
                    if !summary.byState.isEmpty {
                        Text("By state").font(.headline)
                        ForEach(summary.byState.sorted { $0.value > $1.value }, id: \.key) { state, count in
                            HStack { Text(state); Spacer(); Text(String(count)).foregroundStyle(.secondary) }
                        }
                    }
                    Text("Read " + records.lastRead.formatted(date: .omitted, time: .standard) + " — refreshed every 5 seconds from state.json.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func card(_ title: String, _ value: String, _ tint: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title.bold()).foregroundStyle(tint ?? .primary)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct ActionsView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var records: Records
    @State private var limit = 20
    @State private var acceptWarning = false
    @State private var autoSend = true
    @State private var autoInbox = true
    @State private var lastRun = ""

    var body: some View {
        Form {
            Section("Write letters") {
                Stepper("Limit: \(limit)", value: $limit, in: 0...100)
                Toggle("I understand some companies may not hold me yet, and the letter gives them my name and email", isOn: $acceptWarning)
                Button("Write letters") {
                    Task { await writeLetters() }
                }
                .disabled(tool.busy)
            }
            Section("Send what is waiting") {
                Button("Send (limit \(limit))") {
                    Task { await send() }
                }
                .disabled(tool.busy)
                Text("Uses the mailbox and Keychain password from \"setup --mail\". A first-time warning can only be answered at a terminal.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Read replies") {
                Button("Check inbox") {
                    Task { await checkInbox() }
                }
                .disabled(tool.busy)
            }
            Section("The whole routine") {
                Toggle("Also send", isOn: $autoSend)
                Toggle("Also read the inbox", isOn: $autoInbox)
                Button("Run auto now") {
                    Task { await runAuto() }
                }
                .disabled(tool.busy)
                Text("The same routine the schedule runs. Its words go to the Log tab.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !lastRun.isEmpty {
                Section("Last run") { Text(lastRun) }
            }
        }
        .formStyle(.grouped)
    }

    private func writeLetters() async {
        let arguments = ["letters", "--limit", String(limit)]
        // The warning is the person's to answer; the checkbox is their yes, typed for them, nothing more.
        let stdin = acceptWarning ? "y\n" : nil
        let result = await tool.run(arguments, stdin: stdin)
        lastRun = summary(result)
        records.refresh()
    }

    private func send() async {
        let result = await tool.run(["send", "--limit", String(limit), "--json"])
        lastRun = summary(result)
        Notify.fromRoutines(result, tool: tool)
        records.refresh()
    }

    private func checkInbox() async {
        let result = await tool.run(["inbox", "--json"])
        lastRun = summary(result)
        Notify.fromRoutines(result, tool: tool)
        records.refresh()
    }

    private func runAuto() async {
        var arguments = ["auto", "--limit", String(limit), "--json"]
        if autoSend { arguments.append("--send") }
        if autoInbox { arguments.append("--inbox") }
        let result = await tool.run(arguments)
        lastRun = summary(result)
        Notify.fromRoutines(result, tool: tool)
        records.refresh()
    }

    private func summary(_ result: ToolResult) -> String {
        if let json = result.json {
            if let sent = json["sent"] as? [String] { return "Sent: \(sent.count). Refused: \((json["refused"] as? [[String: Any]])?.count ?? 0)." }
            if let replies = json["replies"] as? [[String: Any]] { return "Replies read: \(replies.count)." }
            if let written = json["letters_written"] as? Int { return "Letters written: \(written). Waiting to send: \(json["waiting_to_send"] as? Int ?? 0)." }
        }
        return result.ok ? "Done — see the Log tab." : "It stopped — see the Log tab for its words."
    }
}

struct ScheduleView: View {
    @ObservedObject var tool: Tool
    @State private var at = "09:00"
    @State private var every = 0
    @State private var sendMail = true
    @State private var readInbox = true
    @State private var lastStatus = ""

    var body: some View {
        Form {
            Section("The Mac's own schedule (launchd)") {
                TextField("Daily at (HH:MM)", text: $at)
                Stepper("Or every \(every) hours (0 = daily)", value: $every, in: 0...720)
                Toggle("Each run also sends", isOn: $sendMail)
                Toggle("Each run also reads the inbox", isOn: $readInbox)
                HStack {
                    Button("Install") { Task { await install() } }
                    Button("Status") { Task { await status() } }
                    Button("Run now") { Task { await runNow() } }
                    Button("Remove", role: .destructive) { Task { await remove() } }
                }
                .disabled(tool.busy)
                Text("Runs \"auto\" as you, at the set time, whether or not this app is open. Its words go to auto.log beside your records.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !lastStatus.isEmpty {
                Section("Last answer") { Text(lastStatus) }
            }
        }
        .formStyle(.grouped)
    }

    private func install() async {
        var arguments = ["schedule", "install"]
        if every > 0 { arguments += ["--every", String(every)] } else { arguments += ["--at", at] }
        if sendMail { arguments.append("--send") }
        if readInbox { arguments.append("--inbox") }
        let result = await tool.run(arguments)
        lastStatus = text(result)
    }

    private func status() async {
        lastStatus = text(await tool.run(["schedule", "status"]))
    }

    private func runNow() async {
        lastStatus = text(await tool.run(["schedule", "run"]))
    }

    private func remove() async {
        lastStatus = text(await tool.run(["schedule", "remove"]))
    }

    private func text(_ result: ToolResult) -> String {
        (result.out + result.err).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct LogView: View {
    @ObservedObject var tool: Tool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(tool.logLines.enumerated()), id: \.offset) { index, line in
                        Text(line).font(.system(.caption, design: .monospaced)).id(index)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: tool.logLines.count) {
                if let last = tool.logLines.indices.last { proxy.scrollTo(last, anchor: UnitPoint.bottom) }
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var config: Config

    var body: some View {
        Form {
            Section("Where the tool lives") {
                TextField("Repository folder", text: $config.repoPath, prompt: Text("~/Code/f-ck_data_brokers"))
                Text("The checkout with fuck_data_brokers.py in it. When empty, the installed package is used instead.")
                    .font(.caption).foregroundStyle(.secondary)
                TextField("Python", text: $config.pythonPath, prompt: Text("/usr/bin/python3"))
                Text("Any Python 3.8 or newer. The tool needs no packages.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Where your records live") {
                TextField("FDB_HOME", text: $config.fdbHome, prompt: Text("(empty = ~/.fuck_data_brokers)"))
                Text("The folder with state.json and the outbox. Must match what the CLI and the schedule use.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(width: 520)
    }
}
