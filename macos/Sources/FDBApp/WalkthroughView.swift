// The first-run walkthrough as a wizard: a welcome screen, then five steps in a two-pane layout
// (step list on the left, the current step on the right), each step opening its screen as a sheet.
// Progress counts steps actually Done or Skipped, never position. Done is state.json / mail.json
// truth, re-checked on every render; a skip never hides a step that is done. Nothing here mentions
// the terminal — this window is the whole experience.

import SwiftUI

struct WalkthroughView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var records: Records
    @ObservedObject var config: Config

    @State private var started = false
    @State private var selectedStep: WalkthroughStep? = .details
    @State private var openingScreen = false
    // The details step is a form in the wizard pane, not a sheet: its fields live here.
    @State private var profileText: [String: String] = [:]
    @State private var profileToggles: [String: Bool] = [:]
    /// One entry, one list: the top address is the first one (letters are sent
    /// from it, brokers reply there); the rest are the addresses brokers may
    /// hold. Sorted with the arrow buttons, removed with the trash.
    @State private var emailEntries: [String] = []
    @State private var newEmail = ""
    @State private var profileRefusal = ""
    @State private var profileResult = ""
    @State private var profilePage = 0

    /// The details entry as three short pages, in the tool's prompt order, so each
    /// page fits the pane with its labels visible and the footer never clipped.
    private static let profilePages: [(title: String, ids: [String])] = [
        ("Name and email", ["name", "email", "email2", "reply_only", "alias_domain"]),
        ("Where you live", ["country", "city", "region"]),
        ("Location for your request", ["place"]),
    ]

    private var stepIndex: Int {
        WalkthroughStep.allCases.firstIndex(of: selectedStep ?? .details) ?? 0
    }

    private var finished: Bool { selectedStep == nil }

    private var summary: Summary? {
        if case .loaded(let summary) = records.load { return summary }
        return nil
    }

    private var mail: MailFacts { MailFacts.load(fromPath: config.mailFile) }

    private var completedCount: Int {
        WalkthroughStep.allCases.filter { status(of: $0) != "Not done" }.count
    }

    private func status(of step: WalkthroughStep) -> String {
        if let summary, step.isDone(summary: summary, mail: mail) { return "Done" }
        if WalkthroughSkip.skipped.contains(step.id) { return "Skipped" }
        return "Not done"
    }

    private func statusIcon(_ status: String) -> String {
        switch status {
        case "Done": return "checkmark.circle.fill"
        case "Skipped": return "arrow.forward.circle"
        default: return "circle"
        }
    }

    var body: some View {
        if !started {
            welcome
        } else if finished {
            completion
        } else {
            wizard
        }
    }

    // MARK: Welcome

    private var welcome: some View {
        VStack(spacing: 18) {
            Image(systemName: "paperplane")
                .font(.system(size: 52, weight: .medium))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
            Text("Welcome to Fuck Data Brokers").font(.largeTitle.bold())
            Text("Data brokers sell your name, address and habits to strangers. This app writes them "
                + "proper removal letters, in your name, and follows up until they say they deleted you.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(WalkthroughStep.allCases) { step in
                    HStack(spacing: 10) {
                        Image(systemName: ScreenIcon.forID(step.destination))
                            .foregroundStyle(.tint).frame(width: 24)
                        Text(step.title)
                            .font(.callout)
                        if step.optional {
                            Text("(optional)").foregroundStyle(.secondary).font(.callout)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
            Text("Five short steps, a few minutes. Everything stays on this Mac, and you can skip any "
                + "step and come back to it later.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
            HStack(spacing: 12) {
                Button("Skip for now") {
                    config.walkthroughDismissed = true
                    config.showWalkthrough = false
                }
                Button("Get started") { started = true }
                    .buttonStyle(.borderedProminent)
            }
            Text("Skipping leaves the Dashboard empty until you set up your details — you can reopen setup any time from Settings.")
                .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Wizard

    private var wizard: some View {
        let step = WalkthroughStep.allCases[stepIndex]
        // NavigationSplitView, not HSplitView: the column width below only takes
        // effect in a split view, and an HSplitView split the window 50/50.
        return NavigationSplitView {
            List(selection: $selectedStep) {
                ForEach(WalkthroughStep.allCases) { listed in
                    HStack(spacing: 8) {
                        Image(systemName: statusIcon(status(of: listed)))
                            .foregroundStyle(status(of: listed) == "Done" ? .green : .secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(listed.title).font(.callout)
                            Text(status(of: listed)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .tag(listed)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 240, ideal: 256, max: 320)
        } detail: {
            if step == .details {
                // The first step is the prerequisite for everything else, so it gets its
                // fields here instead of a sheet: no Skip, only Exit (back to the
                // Dashboard) or Next (save, then move on).
                profileForm
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: Double(completedCount), total: Double(WalkthroughStep.allCases.count))
                        Text("\(completedCount) of \(WalkthroughStep.allCases.count) done")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 12) {
                        Image(systemName: ScreenIcon.forID(step.destination))
                            .font(.title).foregroundStyle(.tint).frame(width: 36, height: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title).font(.title2.bold())
                            Text(step.blurb).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Text(step.detail).font(.callout)
                    Spacer()
                    HStack(spacing: 12) {
                        if stepIndex > 0 {
                            Button("Back") { selectedStep = WalkthroughStep.allCases[stepIndex - 1] }
                                .buttonStyle(.borderless)
                        }
                        Spacer()
                        Button(status(of: step) == "Done" ? "Next" : "Skip this step") { advance() }
                        Button(step.actionTitle) { openingScreen = true }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .sheet(isPresented: $openingScreen) {
            if let screen = Catalog.screens.first(where: { $0.id == step.destination }) {
                ScreenView(tool: tool, records: records, screen: screen)
                    .frame(minWidth: 560, minHeight: 480)
            }
        }
    }

    // MARK: Details, inline

    private var profileForm: some View {
        let page = Self.profilePages[min(profilePage, Self.profilePages.count - 1)]
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: Double(completedCount), total: Double(WalkthroughStep.allCases.count))
                Text("\(completedCount) of \(WalkthroughStep.allCases.count) done · page \(profilePage + 1) of \(Self.profilePages.count)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Image(systemName: ScreenIcon.forID("setup-profile"))
                    .font(.title).foregroundStyle(.tint).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your details").font(.title2.bold())
                    Text(page.title).font(.callout).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                if profilePage == 0 {
                    profileControl(YouScreens.profile.fields.first { $0.id == "name" }!)
                    emailSection
                    // "First address is new" is not asked during first-time setup:
                    // it only matters once letters are written, and setup can be
                    // re-run later from the sidebar, which redrafts them. The
                    // toggle lives on the Your details screen there.
                    profileControl(YouScreens.profile.fields.first { $0.id == "alias_domain" }!,
                                   helpOverride: "A domain you own that delivers any address at it to your mailbox. Each broker gets its own address there, e.g. spokeo@optout.example.com, so mail sold on names the broker; letters still find you by the addresses above.")
                } else {
                    ForEach(YouScreens.profile.fields.filter { page.ids.contains($0.id) }) { field in
                        profileControl(field)
                    }
                }
            }
            .frame(maxWidth: 560)
            Spacer()
            if !profileRefusal.isEmpty {
                Label(profileRefusal, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            if !profileResult.isEmpty {
                Label(profileResult, systemImage: "checkmark.circle").foregroundStyle(.green)
            }
            HStack(spacing: 12) {
                if profilePage == 0 {
                    Button("Exit") {
                        config.walkthroughDismissed = true
                        config.showWalkthrough = false
                    }
                    .buttonStyle(.borderless)
                } else {
                    Button("Back") { profilePage -= 1 }
                        .buttonStyle(.borderless)
                }
                Spacer()
                if tool.busy { ProgressView().controlSize(.small) }
                Button(profilePage + 1 < Self.profilePages.count ? "Next" : "Save and continue") {
                    if profilePage + 1 < Self.profilePages.count {
                        profilePage += 1
                    } else {
                        saveProfile()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(tool.busy)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { seedProfile() }
    }

    private func seedProfile() {
        if profileText.isEmpty {
            for field in YouScreens.profile.fields where field.kind != .toggle {
                profileText[field.id] = field.def
            }
            for field in YouScreens.profile.fields where field.kind == .toggle {
                profileToggles[field.id] = field.defOn
            }
        }
    }

    private func profileBinding(_ field: Field) -> Binding<String> {
        Binding(get: { profileText[field.id] ?? field.def }, set: { profileText[field.id] = $0 })
    }

    /// One entry, one list: the top address is the first one. SwiftUI has no
    /// native sortable list control, so reorder is up/down arrow buttons.
    private var emailSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Email addresses").font(.callout)
            HStack(spacing: 8) {
                TextField("", text: $newEmail, prompt: Text("e.g. avery@example.com"))
                Button("Add") { addEmail() }
            }
            ForEach(Array(emailEntries.enumerated()), id: \.offset) { index, address in
                HStack(spacing: 8) {
                    Text(address).font(.callout)
                    if index == 0 {
                        Text("First").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { moveEmail(index, by: -1) } label: { Image(systemName: "chevron.up") }
                        .disabled(index == 0)
                    Button { moveEmail(index, by: 1) } label: { Image(systemName: "chevron.down") }
                        .disabled(index == emailEntries.count - 1)
                    Button { emailEntries.remove(at: index) } label: { Image(systemName: "trash") }
                }
            }
            Text("The first address is where letters are sent from and brokers reply. Add each address once; use the arrows to make one first. If your first address was made only for these requests, set that later on the Your details screen.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func addEmail() {
        let value = newEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        guard Plausible.email(value), !emailEntries.contains(value) else {
            profileRefusal = "That does not look like a new email address, different from the ones listed."
            return
        }
        profileRefusal = ""
        emailEntries.append(value)
        newEmail = ""
    }

    private func moveEmail(_ index: Int, by delta: Int) {
        let target = index + delta
        guard emailEntries.indices.contains(target) else { return }
        emailEntries.swapAt(index, target)
    }

    @ViewBuilder
    private func profileControl(_ field: Field, helpOverride: String? = nil) -> some View {
        // Explicit label above each control: a bare TextField shows its label
        // only as placeholder text, which disappears once typed in.
        VStack(alignment: .leading, spacing: 4) {
            Text(field.label).font(.callout)
            switch field.kind {
            case .text, .number:
                TextField("", text: profileBinding(field), prompt: Text(field.placeholder))
            case .choice(let options):
                Picker("", selection: profileBinding(field)) {
                    ForEach(options, id: \.self) { option in
                        Text(option.isEmpty ? "(leave blank)" : option).tag(option)
                    }
                }
            case .toggle:
                Toggle("", isOn: Binding(get: { profileToggles[field.id] ?? field.defOn },
                                         set: { profileToggles[field.id] = $0 }))
            default:
                EmptyView()
            }
            if let helpOverride {
                Text(helpOverride).font(.caption).foregroundStyle(.secondary)
            } else if !field.help.isEmpty {
                Text(field.help).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func saveProfile() {
        // The list's top address is the first one; the rest join into the
        // comma-separated answer the tool asks for.
        if let first = emailEntries.first {
            profileText["email"] = first
            profileText["email2"] = emailEntries.dropFirst().joined(separator: ", ")
        }
        profileToggles["reply_only"] = false  // never asked during first-time setup
        let values = Values(text: profileText, toggles: profileToggles)
        profileRefusal = YouScreens.profile.check(values) ?? ""
        if !profileRefusal.isEmpty { profileResult = ""; return }
        profileResult = ""
        let built = YouScreens.profile.build(values, records.facts)
        Task {
            let result = await tool.run(built.argv, stdin: built.stdin)
            records.refresh()
            if result.ok, let summary = summary, WalkthroughStep.details.isDone(summary: summary, mail: mail) {
                selectedStep = .list
            } else if result.ok {
                profileResult = "Saved, but the location still needs a valid pick — choose one and try Next again."
            } else {
                profileRefusal = "It stopped (exit \(result.status)) — its words are in the Log."
            }
        }
    }

    private var completion: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 52, weight: .medium))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
            Text("You're set").font(.largeTitle.bold())
            Text("Every step is done or skipped. The Dashboard is your home from here — it shows what "
                + "needs attention and lets you run a round. You can reopen setup any time from Settings.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
            Button("Open the Dashboard") {
                config.walkthroughDismissed = true
                config.showWalkthrough = false
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func advance() {
        let step = WalkthroughStep.allCases[stepIndex]
        if !(summary.map { step.isDone(summary: $0, mail: mail) } ?? false) {
            WalkthroughSkip.mark(step)
        }
        openingScreen = false
        if stepIndex + 1 < WalkthroughStep.allCases.count {
            selectedStep = WalkthroughStep.allCases[stepIndex + 1]
        } else {
            selectedStep = nil
        }
    }
}
