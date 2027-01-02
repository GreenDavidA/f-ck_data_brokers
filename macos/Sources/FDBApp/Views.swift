// The window: a sidebar over every command the tool has, a dashboard over its records, and the words
// of the last runs. Nothing here invents a workflow — every action is a command a person could type.

import SwiftUI

struct ContentView: View {
    @StateObject private var tool: Tool
    @StateObject private var records: Records
    @StateObject private var config: Config
    @State private var selection = "dashboard"
    /// The list downloads itself once per launch when a profile exists but
    /// no list does — the same rule as the walkthrough, for users who
    /// dismissed the wizard with only their details saved.
    @State private var startupListAttempted = false

    init(config: Config) {
        _config = StateObject(wrappedValue: config)
        _tool = StateObject(wrappedValue: Tool(config: config))
        _records = StateObject(wrappedValue: Records(config: config))
    }

    private var destination: LaunchGate.Destination {
        LaunchGate.destination(showWalkthrough: config.showWalkthrough,
                               walkthroughDismissed: config.walkthroughDismissed,
                               introSeen: config.introSeen, load: records.load,
                               mail: MailFacts.load(fromPath: config.mailFile),
                               skipped: WalkthroughSkip.skipped,
                               reviewed: WalkthroughReview.reviewed)
    }

    var body: some View {
        if destination == .splash {
            AgentView(onDismiss: { config.introSeen = true })
                .frame(minWidth: 860, minHeight: 560)
                .task { Notify.askPermission() }
        } else if destination == .walkthrough {
            WalkthroughView(tool: tool, records: records, config: config)
                .tint(Design.accent)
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
                                    Label(screen.title, systemImage: ScreenIcon.forID(screen.id)).tag(screen.id)
                                    // Review drafts is a view, not a command:
                                    // it sits between Write letters and Send,
                                    // showing the page `letters` wrote.
                                    if screen.id == "letters" {
                                        Label("Review drafts", systemImage: ScreenIcon.forID("review")).tag("review")
                                    }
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
                .navigationSplitViewColumnWidth(min: 240, ideal: 256)
            } detail: {
                detail
            }
            .navigationSplitViewStyle(.balanced)
            .tint(Design.accent)
            .frame(minWidth: 860, minHeight: 560)
            .task {
                Notify.askPermission()
                await autoDownloadListOnStartup()
            }
        }
    }

    private func autoDownloadListOnStartup() async {
        guard LaunchGate.shouldDownloadList(load: records.load, attempted: startupListAttempted,
                                           busy: tool.busy) else { return }
        startupListAttempted = true
        _ = await tool.run(["brokers"])
        records.refresh()
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case "dashboard":
            DashboardView(tool: tool, records: records, config: config, navigate: { selection = $0 })
        case "log":
            LogView(tool: tool, config: config)
        case "schedule":
            ScheduleView(config: config, navigate: { selection = $0 })
        case "review":
            DraftLettersView(tool: tool, records: records, config: config)
                .navigationTitle("Review drafts")
        case "":
            ContentUnavailableView("Nothing selected", systemImage: "sidebar.left",
                                   description: Text("Pick something from the list."))
        default:
            if let screen = Catalog.screens.first(where: { $0.id == selection }) {
                ScreenView(tool: tool, records: records, screen: screen,
                           navigate: { selection = $0 }).id(screen.id)
            } else {
                ContentUnavailableView("Nothing selected", systemImage: "sidebar.left",
                                       description: Text("Pick something from the list."))
            }
        }
    }
}

/// One tappable list row: leading icon (optional), title, trailing value or
/// detail, chevron. Used for Dashboard widgets and stance rows alike.
struct NavigationRow: View {
    let title: String
    var detail: String? = nil
    var systemImage: String? = nil
    var trailing: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.title3).foregroundStyle(.tint).frame(width: 32, height: 32)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(detail == nil && trailing == nil ? .body : .headline)
                    if let detail {
                        Text(detail).font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let trailing {
                    Text(trailing).foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct DashboardView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var records: Records
    @ObservedObject var config: Config
    let navigate: (String) -> Void
    // The mail and schedule facts come from disk in the app; tests
    // inject fakes, as Records does with its state loader.
    private let mailLoader: (String) -> MailFacts
    private let scheduleLoader: (String) -> ScheduleFacts?
    private let scheduleInstalledAt: (String) -> Bool

    init(tool: Tool, records: Records, config: Config, navigate: @escaping (String) -> Void,
         mailLoader: @escaping (String) -> MailFacts = MailFacts.load,
         scheduleLoader: @escaping (String) -> ScheduleFacts? = ScheduleFacts.load,
         scheduleInstalledAt: @escaping (String) -> Bool = ScheduleFacts.installed) {
        _tool = ObservedObject(wrappedValue: tool)
        _records = ObservedObject(wrappedValue: records)
        _config = ObservedObject(wrappedValue: config)
        self.navigate = navigate
        self.mailLoader = mailLoader
        self.scheduleLoader = scheduleLoader
        self.scheduleInstalledAt = scheduleInstalledAt
    }

    private var mail: MailFacts { mailLoader(config.mailFile) }
    private var scheduleInstalled: Bool { scheduleInstalledAt(config.plistFile) }
    private var schedule: ScheduleFacts? { scheduleLoader(config.plistFile) }

    var body: some View {
        switch records.load {
        case .notSetYet:
            ContentUnavailableView("No records yet", systemImage: "tray",
                description: Text("Set up your details to get started, or point this app at your existing records in Settings. The dashboard only reads your records — it never changes anything by itself."))
                .navigationTitle("Dashboard")
        case .unreadable(let why):
            ContentUnavailableView("The records cannot be read", systemImage: "exclamationmark.triangle",
                description: Text(why + "\nChecked " + config.stateFile))
                .navigationTitle("Dashboard")
        case .loaded(let summary):
            let widgets = DashboardModel.widgets(summary: summary, mail: mail,
                                                 scheduleInstalled: scheduleInstalled, schedule: schedule)
            List {
                Section("At a glance") {
                    HStack(spacing: 12) {
                        ForEach(DashboardModel.overviewStats(summary: summary)) { stat in
                            statTile(stat)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                }
                Section("Overview") {
                    HStack(spacing: 12) {
                        Image(systemName: "person").font(.title2).foregroundStyle(.tint)
                            .frame(width: 32, height: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(summary.name.isEmpty ? "Your requests" : summary.name).font(.title3.bold())
                            if !summary.email.isEmpty {
                                Text(summary.email).foregroundStyle(.secondary)
                            }
                            Text("\(summary.brokers) brokers on the list").foregroundStyle(.secondary)
                        }
                    }
                    if !Walkthrough.isComplete(summary: summary, mail: mail, skipped: WalkthroughSkip.skipped,
                                               reviewed: WalkthroughReview.reviewed) {
                        Button("Continue setup") { config.showWalkthrough = true }
                            .buttonStyle(.borderedProminent)
                    }
                    QuickActionsCluster(actions: DashboardModel.quickActions(mail: mail),
                                        disabled: tool.busy) { runQuick($0) }
                }
                if DashboardModel.isAllQuiet(widgets: widgets, scheduleInstalled: scheduleInstalled) {
                    Section("All quiet") {
                        Text(DashboardModel.allQuietText(summary: summary, schedule: schedule)).font(.title3)
                    }
                }
                if !widgets.isEmpty {
                    Section("Needs attention") {
                        ForEach(widgets) { widget in
                            widgetCard(widget)
                        }
                    }
                }
                Section("Requests by state") {
                    stateBreakdown(summary)
                }
                Section("Your settings") {
                    stanceRow("Work contacts", summary.business ? "written to" : "not written to", "business")
                    stanceRow("Registry only", summary.registered ? "on" : "off", "registered")
                    stanceRow("App platforms", summary.avoidApps ? "excluded" : "named only", "apps")
                }
                Section {
                    Text(DashboardModel.footer).font(.caption).foregroundStyle(.secondary)
                    Text("Read " + records.lastRead.formatted(date: .omitted, time: .standard)
                        + " — refreshed every 5 seconds from state.json.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Dashboard")
            .toolbar {
                ToolbarItem {
                    Button { records.refresh() } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .keyboardShortcut("r", modifiers: .command)
                }
            }
        }
    }

    private func stanceRow(_ label: String, _ value: String, _ destination: String) -> some View {
        NavigationRow(title: label, trailing: value) { navigate(destination) }
    }

    /// One "At a glance" tile: the count is the biggest thing on the
    /// tile and carries the tone colour; the icon is small, and the
    /// label is a plain subheadline. Colour means action: red is
    /// already late, orange is waiting to go, green is done.
    private func statTile(_ stat: OverviewStat) -> some View {
        VStack(spacing: 4) {
            Image(systemName: stat.systemImage).font(.title3)
                .foregroundStyle(toneColor(stat.tone))
            Text(String(stat.value)).font(.title.bold())
                .foregroundStyle(toneColor(stat.tone))
            Text(stat.label).font(.subheadline).foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityIdentifier("dashboard.stat." + stat.id)
    }

    private func toneColor(_ tone: OverviewStat.Tone) -> Color {
        switch tone {
        case .attention: return .red
        case .action: return .orange
        case .success: return .green
        case .neutral: return .secondary
        }
    }

    private static let breakdownPalette: [Color] = [
        .accentColor, .blue, .green, .orange, .purple, .pink, .teal, .brown, .gray,
    ]

    private func breakdownColor(_ index: Int) -> Color {
        Self.breakdownPalette[index % Self.breakdownPalette.count]
    }

    /// "Requests by state" as a proportional stacked bar with a legend,
    /// so the distribution reads at a glance instead of as more rows.
    @ViewBuilder
    private func stateBreakdown(_ summary: Summary) -> some View {
        let chips = DashboardModel.toplineChips(summary: summary)
        Group {
            if chips.isEmpty {
                Text("No requests yet.").foregroundStyle(.secondary)
            } else {
                let total = chips.reduce(0) { $0 + $1.count }
                GeometryReader { proxy in
                    HStack(spacing: 2) {
                        ForEach(Array(chips.enumerated()), id: \.element.phrase) { index, chip in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(breakdownColor(index))
                                .frame(width: max(4, proxy.size.width * CGFloat(chip.count) / CGFloat(total)))
                        }
                    }
                }
                .frame(height: 14)
                ForEach(Array(chips.enumerated()), id: \.element.phrase) { index, chip in
                    HStack(spacing: 6) {
                        Circle().fill(breakdownColor(index)).frame(width: 8, height: 8)
                        Text(chip.phrase)
                        Spacer()
                        Text(String(chip.count)).foregroundStyle(.secondary)
                    }
                    .font(.caption)
                }
            }
        }
    }

    /// A needs-attention card: tinted icon, title and detail, chevron.
    /// Attention widgets (warning, held, chase, bounced, cant-send)
    /// carry the red tint; the rest use the accent.
    private func widgetCard(_ widget: DashboardWidget) -> some View {
        Button { navigate(widget.destination) } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill((widget.isAttention ? Color.red : Color.accentColor).opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: widget.systemImage)
                        .foregroundStyle(widget.isAttention ? Color.red : Color.accentColor)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(widget.title).font(.callout.weight(.semibold))
                    Text(widget.detail).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dashboard.widget." + widget.id)
    }

    private func runQuick(_ argv: [String]) {
        let before: Summary? = if case .loaded(let summary) = records.load { summary } else { nil }
        Task {
            let result = await tool.run(argv)
            records.refresh()
            let after: Summary? = if case .loaded(let summary) = records.load { summary } else { nil }
            Notify.fromRun(before: before, after: after, result: result)
        }
    }
}

/// The one floating cluster: Liquid Glass on macOS 26+ (the only hand-built glass in the app;
/// standard controls adopt it automatically), bordered-prominent buttons below 26.
struct QuickActionsCluster: View {
    let actions: [(id: String, title: String, argv: [String])]
    let disabled: Bool
    let run: ([String]) -> Void

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    ForEach(actions, id: \.id) { action in
                        Button(action.title) { run(action.argv) }
                            .buttonStyle(.glass)
                            .glassEffect()
                            .disabled(disabled)
                    }
                }
            }
        } else {
            HStack(spacing: 12) {
                ForEach(actions, id: \.id) { action in
                    Button(action.title) { run(action.argv) }
                        .buttonStyle(.borderedProminent)
                        .disabled(disabled)
                }
            }
        }
    }
}

struct ScheduleView: View {
    @ObservedObject var config: Config
    let navigate: (String) -> Void

    @State private var atDate = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var mode = 0  // 0 = daily, 1 = every N hours
    @State private var every = 6
    @State private var sendMail = true
    @State private var readInbox = true
    @State private var limit = 20
    @State private var lastStatus = ""
    @State private var current: ScheduleFacts? = nil
    @State private var currentMissing = false
    @State private var confirmRemove = false

    var body: some View {
        Form {
            Section("Current") {
                if currentMissing {
                    Text("Installed, but the plist cannot be read. Run install again.")
                } else if let current {
                    LabeledContent("When", value: current.dailyAt.map { "Daily at \($0)" }
                        ?? (current.everyHours.map { "Every \($0) hour(s)" } ?? "Installed"))
                    LabeledContent("Sends", value: current.send ? "Yes" : "No")
                    LabeledContent("Reads the inbox", value: current.inbox ? "Yes" : "No")
                    if let limit = current.limit {
                        LabeledContent("New letters each run", value: String(limit))
                    }
                } else {
                    Text("Nothing is scheduled.")
                }
            }
            Section("The Mac's own schedule (launchd)") {
                Picker("Runs", selection: $mode) {
                    Text("Daily at").tag(0)
                    Text("Every … hours").tag(1)
                }
                .pickerStyle(.segmented)
                if mode == 0 {
                    DatePicker("Daily at", selection: $atDate, displayedComponents: .hourAndMinute)
                } else {
                    Stepper("Every \(every) hours", value: $every, in: 1...720)
                }
                Toggle("Each run also sends", isOn: $sendMail)
                Text("Sending on schedule needs a remembered mailbox password (launchd carries no environment). "
                    + "Set it on the Mailbox screen with Remember.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Each run also reads the inbox", isOn: $readInbox)
                Text("Reading the inbox needs a configured mailbox. Set it on the Mailbox screen.")
                    .font(.caption).foregroundStyle(.secondary)
                Stepper("New letters each run: \(limit) (0–200)", value: $limit, in: 0...200)
                HStack {
                    Button("Install") { install() }
                        .buttonStyle(.borderedProminent)
                    Button("Status") { status() }
                    Button("Run now") { runNow() }
                    Button("Remove", role: .destructive) { confirmRemove = true }
                }
                Text("Runs \"auto\" as you, at the set time, whether or not this app is open. Its words go to auto.log beside your records.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !lastStatus.isEmpty {
                Section("Last answer") { Text(lastStatus) }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Schedule")
        .confirmationDialog("Remove the schedule?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The LaunchAgent is uninstalled. Nothing will run on its own until you install it again.")
        }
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

    private func install() {
        lastStatus = Schedule.install(config: config, at: atString, everyHours: mode == 1 ? every : 0,
                                      send: sendMail, inbox: readInbox, limit: limit)
        refreshCurrent()
    }

    private func status() {
        lastStatus = Schedule.status(config: config)
    }

    private func runNow() {
        lastStatus = Schedule.runNow(config: config)
    }

    private func remove() {
        lastStatus = Schedule.remove(config: config)
        refreshCurrent()
    }
}

struct LogView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var config: Config
    @State private var scheduledLines: [String] = []
    @State private var source = 0  // 0 = app-driven, 1 = scheduled
    @State private var searchText = ""

    private var lines: [String] {
        let all = source == 0 ? tool.logLines : scheduledLines
        guard !searchText.isEmpty else { return all }
        return all.filter { $0.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Picker("Source", selection: $source) {
                    Text("App-driven runs").tag(0)
                    Text("Scheduled runs").tag(1)
                }
                .pickerStyle(.segmented)
                TextField("Search", text: $searchText, prompt: Text("Search"))
                Button("Copy shown") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
                }
            }
            if source == 1 {
                Text("auto.log, as launchd wrote it — read-only. The app never parses or edits it.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if lines.isEmpty {
                ContentUnavailableView(source == 0 ? "No runs yet" : "No scheduled runs yet",
                                       systemImage: "text.alignleft",
                                       description: Text(source == 0
                                                           ? "Runs started from this app will appear here."
                                                           : "Scheduled runs write to auto.log beside your records."))
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.system(.caption, design: .monospaced))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding()
        .navigationTitle("Log")
        .toolbar {
            ToolbarItem {
                Button { scheduledLines = AppLog.readTail(config.autoLogFile) } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)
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
