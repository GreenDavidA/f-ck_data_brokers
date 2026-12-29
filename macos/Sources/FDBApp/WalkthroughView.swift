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
                Button("Skip setup") {
                    config.walkthroughDismissed = true
                    config.showWalkthrough = false
                }
                Button("Get started") { started = true }
                    .buttonStyle(.borderedProminent)
            }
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
        .sheet(isPresented: $openingScreen) {
            if let screen = Catalog.screens.first(where: { $0.id == step.destination }) {
                ScreenView(tool: tool, records: records, screen: screen)
                    .frame(minWidth: 560, minHeight: 480)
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
