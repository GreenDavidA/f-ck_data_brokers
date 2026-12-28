// The window: a sidebar over every command the tool has, a dashboard over its records, and the words
// of the last runs. Nothing here invents a workflow — every action is a command a person could type.

import SwiftUI

struct ContentView: View {
    @StateObject private var tool: Tool
    @StateObject private var records: Records
    @StateObject private var config: Config
    @State private var selection = "dashboard"

    init(config: Config) {
        _config = StateObject(wrappedValue: config)
        _tool = StateObject(wrappedValue: Tool(config: config))
        _records = StateObject(wrappedValue: Records(config: config))
    }

    private var showWalkthrough: Bool {
        if config.showWalkthrough { return true }
        if config.walkthroughDismissed { return false }
        switch records.load {
        case .notSetYet: return true
        case .loaded(let summary): return !summary.hasProfile
        case .unreadable: return false
        }
    }

    /// The CLI plays its first-run agent only when there is no state.json yet; mirror that with the
    /// app-side introSeen stamp, so the splash precedes the walkthrough exactly once per install.
    private var showSplash: Bool {
        if config.introSeen { return false }
        if case .notSetYet = records.load { return true }
        return false
    }

    var body: some View {
        if showSplash {
            AgentView(onDismiss: { config.introSeen = true })
                .frame(minWidth: 860, minHeight: 560)
                .task { Notify.askPermission() }
        } else if showWalkthrough {
            WalkthroughView(tool: tool, records: records, config: config)
                .frame(minWidth: 860, minHeight: 560)
                .task { Notify.askPermission() }
        } else {
            NavigationSplitView {
                List(selection: $selection) {
                    Section("Dashboard") {
                        Label("Dashboard", systemImage: "chart.bar").tag("dashboard")
                    }
                    ForEach(Catalog.groups) { group in
                        ForEach(group.subgroups) { subgroup in
                            Section(subgroup.name.isEmpty ? group.name : group.name + " › " + subgroup.name) {
                                ForEach(subgroup.screens) { screen in
                                    Label(screen.title, systemImage: group.systemImage).tag(screen.id)
                                }
                            }
                        }
                    }
                    Section("This Mac") {
                        Label("Schedule", systemImage: "calendar").tag("schedule")
                        Label("Log", systemImage: "text.alignleft").tag("log")
                    }
                }
                .listStyle(.sidebar)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250)
            } detail: {
                detail
            }
            .navigationSplitViewStyle(.balanced)
            .frame(minWidth: 860, minHeight: 560)
            .task { Notify.askPermission() }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case "dashboard":
            DashboardView(tool: tool, records: records, config: config, navigate: { selection = $0 })
        case "log":
            LogView(tool: tool, config: config)
        case "schedule":
            ScheduleView(tool: tool, config: config, navigate: { selection = $0 })
        case "":
            ContentUnavailableView("Nothing selected", systemImage: "sidebar.left",
                                   description: Text("Pick something from the list."))
        default:
            if let screen = Catalog.screens.first(where: { $0.id == selection }) {
                ScreenView(tool: tool, records: records, screen: screen).id(screen.id)
            } else {
                ContentUnavailableView("Nothing selected", systemImage: "sidebar.left",
                                       description: Text("Pick something from the list."))
            }
        }
    }
}

struct DashboardView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var records: Records
    @ObservedObject var config: Config
    let navigate: (String) -> Void

    private var mail: MailFacts { MailFacts.load(fromPath: config.mailFile) }
    private var scheduleInstalled: Bool { ScheduleFacts.installed(atPath: config.plistFile) }
    private var schedule: ScheduleFacts? { ScheduleFacts.load(fromPath: config.plistFile) }

    var body: some View {
        ScrollView {
            switch records.load {
            case .notSetYet:
                ContentUnavailableView("No records yet", systemImage: "tray",
                    description: Text("Run the tool once in a terminal (setup, then letters), or point this app at your records in Settings. The dashboard reads the same state.json the CLI keeps — it never changes anything by itself."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            case .unreadable(let why):
                ContentUnavailableView("The records cannot be read", systemImage: "exclamationmark.triangle",
                    description: Text(why + "\nChecked " + config.stateFile))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            case .loaded(let summary):
                VStack(alignment: .leading, spacing: 14) {
                    Text(summary.name.isEmpty ? "Your requests" : summary.name).font(.title.bold())
                    if !summary.email.isEmpty {
                        Text(summary.email).foregroundStyle(.secondary)
                    }
                    if !Walkthrough.isComplete(summary: summary, mail: mail, skipped: WalkthroughSkip.skipped) {
                        Button("Continue setup") { config.showWalkthrough = true }
                            .buttonStyle(.borderedProminent)
                    }
                    HStack {
                        ForEach(DashboardModel.quickActions(mail: mail), id: \.id) { action in
                            Button(action.title) { runQuick(action.argv) }
                                .disabled(tool.busy)
                        }
                    }
                    let widgets = DashboardModel.widgets(summary: summary, mail: mail,
                                                         scheduleInstalled: scheduleInstalled, schedule: schedule)
                    if DashboardModel.isAllQuiet(widgets: widgets, scheduleInstalled: scheduleInstalled) {
                        Text(DashboardModel.allQuietText(summary: summary, schedule: schedule))
                            .font(.title3)
                    }
                    ForEach(widgets) { widget in
                        Button(action: { navigate(widget.destination) }) {
                            HStack {
                                Image(systemName: widget.systemImage)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(widget.title).font(.headline)
                                    Text(widget.detail).font(.callout).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Text("By state").font(.headline)
                    ForEach(DashboardModel.toplineChips(summary: summary), id: \.phrase) { chip in
                        HStack { Text(chip.phrase); Spacer(); Text(String(chip.count)).foregroundStyle(.secondary) }
                    }
                    HStack(spacing: 8) {
                        stanceChip("Work contacts: \(summary.business ? "written to" : "not written to")", "business")
                        stanceChip("Registry only: \(summary.registered ? "on" : "off")", "registered")
                        stanceChip("App platforms: \(summary.avoidApps ? "excluded" : "named only")", "apps")
                        Text("\(summary.brokers) brokers on the list").foregroundStyle(.secondary)
                    }
                    Text(DashboardModel.footer).font(.caption).foregroundStyle(.secondary)
                    Text("Read " + records.lastRead.formatted(date: .omitted, time: .standard) + " — refreshed every 5 seconds from state.json.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .navigationTitle("Dashboard")
        .toolbar {
            ToolbarItem {
                Button("Refresh") { records.refresh() }
            }
        }
    }

    private func stanceChip(_ label: String, _ destination: String) -> some View {
        Button(label) { navigate(destination) }.buttonStyle(.bordered)
    }

    private func runQuick(_ argv: [String]) {
        Task {
            let result = await tool.run(argv)
            Notify.fromRoutines(result, tool: tool)
            records.refresh()
        }
    }
}

struct ScheduleView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var config: Config
    let navigate: (String) -> Void

    @State private var atDate = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var every = 0
    @State private var sendMail = true
    @State private var readInbox = true
    @State private var limit = 20
    @State private var lastStatus = ""
    @State private var current: ScheduleFacts? = nil
    @State private var currentMissing = false

    var body: some View {
        Form {
            Section("Current") {
                if currentMissing {
                    Text("Installed, but the plist cannot be read. Run install again.")
                } else if let current {
                    Text(current.dailyAt.map { "Daily at \($0)" } ?? (current.everyHours.map { "Every \($0) hour(s)" } ?? "Installed"))
                    Text("Flags: \(current.send ? "--send " : "")\(current.inbox ? "--inbox " : "")"
                        + (current.limit.map { "--limit \($0)" } ?? ""))
                } else {
                    Text("Nothing is scheduled.")
                }
            }
            Section("The Mac's own schedule (launchd)") {
                DatePicker("Daily at", selection: $atDate, displayedComponents: .hourAndMinute)
                    .disabled(every > 0)
                Stepper("Or every \(every) hours (0 = daily)", value: $every, in: 0...720)
                Toggle("Each run also sends", isOn: $sendMail)
                Text("Sending on schedule needs a remembered mailbox password (launchd carries no environment). "
                    + "Set it on the Mailbox screen with Remember.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Each run also reads the inbox", isOn: $readInbox)
                Text("Reading the inbox needs a configured mailbox. Set it on the Mailbox screen.")
                    .font(.caption).foregroundStyle(.secondary)
                Stepper("New letters each run: \(limit) (0–200)", value: $limit, in: 0...200)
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
        .navigationTitle("Schedule")
        .onAppear(perform: refreshCurrent)
    }

    private var atString: String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: atDate)
        return String(format: "%02d:%02d", components.hour ?? 9, components.minute ?? 0)
    }

    private func refreshCurrent() {
        currentMissing = ScheduleFacts.installed(atPath: config.plistFile) && ScheduleFacts.load(fromPath: config.plistFile) == nil
        current = ScheduleFacts.load(fromPath: config.plistFile)
    }

    private func install() async {
        lastStatus = text(await tool.run(ScheduleFacts.installArguments(at: atString, every: every,
                                                                        send: sendMail, inbox: readInbox, limit: limit)))
        refreshCurrent()
    }

    private func status() async {
        lastStatus = text(await tool.run(["schedule", "status"]))
    }

    private func runNow() async {
        lastStatus = text(await tool.run(["schedule", "run"]))
    }

    private func remove() async {
        lastStatus = text(await tool.run(["schedule", "remove"]))
        refreshCurrent()
    }

    private func text(_ result: ToolResult) -> String {
        (result.out + result.err).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct LogView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var config: Config
    @State private var scheduledLines: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("App-driven runs").font(.headline)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(tool.logLines.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.system(.caption, design: .monospaced))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Text("Scheduled runs (auto.log, as launchd wrote it — read-only)").font(.headline)
                Button("Refresh") { scheduledLines = AppLog.readTail(config.autoLogFile) }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(scheduledLines.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.system(.caption, design: .monospaced))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .navigationTitle("Log")
        .toolbar {
            ToolbarItem {
                Button("Refresh") { scheduledLines = AppLog.readTail(config.autoLogFile) }
            }
        }
        .onAppear { scheduledLines = AppLog.readTail(config.autoLogFile) }
    }
}

struct SettingsView: View {
    @ObservedObject var config: Config

    var body: some View {
        Form {
            Section("Where the tool lives") {
                TextField("Repository folder", text: $config.repoPath, prompt: Text("~/Code/f-ck_data_brokers"))
                Text("The checkout with fuck_data_brokers.py in it. When empty, the copy bundled in the app is used instead.")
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
            Section("Getting started") {
                Button("Run setup again") {
                    WalkthroughSkip.clearAll()
                    config.showWalkthrough = true
                }
                Text("Reopens the walkthrough. Skipped steps are forgotten; steps already done in state.json stay done.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .frame(width: 520)
    }
}
